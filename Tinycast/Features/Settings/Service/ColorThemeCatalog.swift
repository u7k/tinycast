import Darwin
import Foundation
import Observation

@MainActor @Observable
final class ColorThemeCatalog {
    let folder: URL
    private(set) var themes = [ColorTheme.defaultTheme]
    private var fileIssues: [String: String] = [:]
    private var selectedID = ColorTheme.defaultTheme.id
    private(set) var completedUserScans = 0
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    var issues: [String: String] {
        guard completedUserScans > 0 else { return [:] }
        guard fileIssues[""] == nil, !fileIssues.keys.contains(where: { ($0 as NSString).deletingPathExtension == selectedID }),
            !themes.contains(where: { $0.id == selectedID })
        else {
            return fileIssues
        }
        var issues = fileIssues
        issues[selectedID + ".json"] = CocoaError(.fileReadNoSuchFile).localizedDescription
        return issues
    }

    init(folder: URL) {
        self.folder = folder
    }

    isolated deinit { refreshTask?.cancel() }

    func select(_ id: String) {
        guard id != selectedID, ColorTheme.isValidID(id) else { return }
        selectedID = id
    }

    func install(from source: URL, replacing: Bool) async throws -> String {
        let theme = try await Self.installFile(from: source, in: folder, replacing: replacing)
        var custom = themes.filter { !ColorTheme.isReservedID($0.id) && $0.id != theme.id }
        custom.append(theme)
        themes = themes.filter { ColorTheme.isReservedID($0.id) } + Self.sorted(custom)
        await refresh().value
        return theme.id
    }

    @discardableResult
    func refresh(reportIssues: Bool = true) -> Task<Void, Never> {
        refreshTask?.cancel()
        let task = Task { [weak self, folder] in
            let result = await Self.scan(folder)
            guard !Task.isCancelled, let self else { return }
            let next = [ColorTheme.defaultTheme] + result.presets + Self.sorted(result.custom)
            if themes != next { themes = next }
            if fileIssues != result.issues { fileIssues = result.issues }
            if reportIssues { completedUserScans += 1 }
        }
        refreshTask = task
        return task
    }

    private static func sorted(_ themes: [ColorTheme]) -> [ColorTheme] {
        themes.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    private struct Snapshot: Sendable {
        var presets: [ColorTheme] = []
        var custom: [ColorTheme] = []
        var issues: [String: String] = [:]
    }

    nonisolated private static let bundled: Snapshot = {
        var result = Snapshot()
        for id in ColorTheme.presetIDs {
            do {
                guard let url = Bundle.main.url(forResource: id, withExtension: "json") else {
                    throw CocoaError(.fileReadNoSuchFile)
                }
                result.presets.append(try ColorTheme.parse(contents(of: url), id: id))
            } catch { result.issues[id + ".json"] = error.localizedDescription }
        }
        return result
    }()

    @concurrent private static func scan(_ folder: URL) async -> Snapshot {
        var result = bundled
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var loadedIDs: Set<String> = []
            for file in try themeFiles(in: folder) {
                if Task.isCancelled { return result }
                let id = file.deletingPathExtension().lastPathComponent
                do {
                    try validate(file, id: id)
                    let theme = try ColorTheme.parse(contents(of: file), id: id)
                    guard loadedIDs.insert(id).inserted else { throw ColorThemeImportError.alreadyExists }
                    result.custom.append(theme)
                } catch {
                    result.issues[file.lastPathComponent] = error.localizedDescription
                }
            }
        } catch { result.issues[""] = error.localizedDescription }
        return result
    }

    nonisolated private static func themeFiles(in folder: URL) throws -> [URL] {
        let files = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [], options: [.skipsHiddenFiles])
        return files.filter { $0.pathExtension.lowercased() == "json" }.sorted { lhs, rhs in
            // Case-sensitive volumes can hold multiple extension spellings for the same theme ID.
            let lhsCanonical = lhs.pathExtension == "json"
            let rhsCanonical = rhs.pathExtension == "json"
            if lhsCanonical != rhsCanonical { return lhsCanonical }
            return lhs.lastPathComponent < rhs.lastPathComponent
        }
    }

    @concurrent private static func installFile(
        from source: URL, in folder: URL, replacing: Bool
    ) async throws -> ColorTheme {
        let id = source.deletingPathExtension().lastPathComponent
        try validate(source, id: id)
        let data = try contents(of: source)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let existing = try themeFiles(in: folder).first { $0.deletingPathExtension().lastPathComponent == id }
        let target = existing ?? folder.appending(path: id + ".json")
        // Atomic replacement on a case-insensitive volume keeps the existing filename's spelling.
        let filename = try? target.resourceValues(forKeys: [.nameKey]).name
        let targetID = filename.map { ($0 as NSString).deletingPathExtension } ?? id
        let theme = try ColorTheme.parse(data, id: targetID)
        if existing != nil && !replacing { throw ColorThemeImportError.alreadyExists }
        if replacing {
            try data.write(to: target, options: .atomic)
        } else {
            let staged = folder.appending(path: "." + UUID().uuidString)
            try data.write(to: staged, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: staged) }
            // Rename without replacement, even if a dotfiles tool installed the ID during validation.
            guard renamex_np(staged.path, target.path, UInt32(RENAME_EXCL)) == 0 else {
                if errno == EEXIST { throw ColorThemeImportError.alreadyExists }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
        return theme
    }

    nonisolated private static func validate(_ url: URL, id: String) throws {
        guard url.lastPathComponent.count <= ColorTheme.maximumNameLength else {
            throw ColorThemeImportError.filenameTooLong
        }
        guard url.isFileURL, url.pathExtension.lowercased() == "json", ColorTheme.isValidID(id) else {
            throw ColorThemeImportError.invalidFile
        }
        guard !ColorTheme.isReservedID(id) else { throw ColorThemeImportError.reservedName }
    }

    nonisolated private static func contents(of url: URL) throws -> Data {
        let resolved = url.resolvingSymlinksInPath()
        guard try resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ColorThemeImportError.invalidFile
        }
        let handle = try FileHandle(forReadingFrom: resolved)
        defer { try? handle.close() }
        let limit = 64 * 1024
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
        return data
    }
}

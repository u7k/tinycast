import Foundation
import Testing

@testable import Tinycast

@MainActor
struct ColorThemeTests {
    @Test func parsesOnlyTheSpecifiedAppearanceAndPreservesAlpha() throws {
        let theme = try ColorTheme.parse(Self.document("Jade", color: "#12345680"), id: "my-jade")
        let color = try #require(theme.colors["textPrimary"])
        #expect(theme.id == "my-jade")
        #expect(theme.name == "Jade")
        #expect(theme.base == .dark)
        #expect(color.red == 18.0 / 255 && color.green == 52.0 / 255 && color.blue == 86.0 / 255)
        #expect(color.alpha == 128.0 / 255)
    }

    @Test func nameLimitsCountCharactersIncludingTheFilenameExtension() throws {
        let accent = "e\u{301}"
        let name = String(repeating: accent, count: 256)
        #expect(try ColorTheme.parse(Self.document(name), id: "accent").name == name)
        #expect(throws: ColorThemeImportError.nameTooLong(String(repeating: accent, count: 20) + "…")) {
            try ColorTheme.parse(Self.document(name + accent), id: "accent")
        }
        let id = String(repeating: accent, count: 251)
        #expect(ColorTheme.isValidID(id))
        #expect(!ColorTheme.isValidID(id + accent))
    }

    @Test func unreadableJSONAndMissingNamesAreReported() {
        #expect(throws: ColorThemeImportError.invalidDocument) {
            try ColorTheme.parse(Data("{".utf8), id: "unfinished")
        }
        #expect(throws: ColorThemeImportError.invalidField("name")) {
            try ColorTheme.parse(Data(#"{"version":2,"colors":{}}"#.utf8), id: "nameless")
        }
    }

    @Test func anOverlongFilenameIsRejectedBeforeOpeningIt() async throws {
        let scratch = try ScratchDirectory()
        let filename = String(repeating: "a", count: 252) + ".json"
        let url = scratch.url.appending(path: filename, directoryHint: .notDirectory)
        let catalog = ColorThemeCatalog(folder: scratch.url)
        await #expect(throws: ColorThemeImportError.filenameTooLong) {
            try await catalog.install(from: url, replacing: false)
        }
        #expect(catalog.themes == [.defaultTheme])
    }

    @Test func anOverlongNameCannotReplaceAnInstalledFile() async throws {
        let scratch = try ScratchDirectory()
        let file = scratch.url.appending(path: "jade.json")
        let catalog = ColorThemeCatalog(folder: scratch.url.appending(path: "themes"))
        let original = Self.document("Jade")
        try original.write(to: file)
        _ = try await catalog.install(from: file, replacing: false)
        try Self.document(String(repeating: "a", count: 257)).write(to: file)
        await #expect(throws: ColorThemeImportError.nameTooLong(String(repeating: "a", count: 20) + "…")) {
            try await catalog.install(from: file, replacing: true)
        }
        #expect(try Data(contentsOf: catalog.folder.appending(path: "jade.json")) == original)
        #expect(catalog.themes.last?.name == "Jade")
    }

    @Test func fixedThemeCanDeclareALightBase() throws {
        let file = ##"{"version":2,"name":"Paper","base":"light","colors":{"textPrimary":"#222222"}}"##
        let theme = try ColorTheme.parse(Data(file.utf8), id: "paper")
        #expect(theme.base == .light)
        #expect(theme.colors["textPrimary"] == ThemeRGBA(hex: "#222222"))
    }

    @Test func legacyThemeKeepsOnePalette() throws {
        let both = ##"{"version":1,"name":"Old","colors":{"dark":{"textPrimary":"#112233"},"light":{}}}"##
        let lightOnly = #"{"version":1,"name":"Paper","colors":{"light":{}}}"#
        let theme = try ColorTheme.parse(Data(both.utf8), id: "old")
        #expect(theme.base == .dark)
        #expect(theme.colors["textPrimary"] == ThemeRGBA(hex: "#112233"))
        #expect(try ColorTheme.parse(Data(lightOnly.utf8), id: "paper").base == .light)
    }

    @Test(arguments: [
        (#"{"version":true,"name":"a","colors":{"dark":{}}}"#, "version"),
        (#"{"version":3,"name":"a","colors":{"dark":{}}}"#, "version"),
        (#"{"version":1,"name":"a","colors":{"purple":{}}}"#, "colors.purple"),
        (#"{"version":1,"name":"a","colors":{"light":null}}"#, "colors.light"),
        (#"{"version":1,"name":"a","colors":{"dark":{"myTokn":"bad"}}}"#, "colors.dark.myTokn"),
        (
            ##"{"version":1,"name":"a","colors":{"dark":{"textPrimary":"#+12345"}}}"##,
            "colors.dark.textPrimary"
        )
    ])
    func reportsInvalidThemeField(_ json: String, _ path: String) {
        #expect(throws: ColorThemeImportError.invalidField(path)) {
            try ColorTheme.parse(Data(json.utf8), id: "my-theme")
        }
    }

    @Test func importConfirmsBeforeReplacingEvenAnInvalidExistingFile() async throws {
        let scratch = try ScratchDirectory()
        let source = scratch.url.appending(path: "jade.json")
        let folder = scratch.url.appending(path: "themes")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: "jade.json")
        try Data("bad".utf8).write(to: target)
        let contents = Self.document("Jade")
        try contents.write(to: source)
        let catalog = ColorThemeCatalog(folder: folder)
        await #expect(throws: ColorThemeImportError.alreadyExists) {
            try await catalog.install(from: source, replacing: false)
        }
        #expect(try Data(contentsOf: target) == Data("bad".utf8))
        #expect(try await catalog.install(from: source, replacing: true) == "jade")
        #expect(try Data(contentsOf: target) == contents)
        #expect(catalog.themes.contains(where: { $0.id == "jade" && $0.name == "Jade" }))
    }

    @Test(.timeLimit(.minutes(1))) func catalogLoadsTheShippedFixedPalettes() async throws {
        let scratch = try ScratchDirectory()
        let catalog = ColorThemeCatalog(folder: scratch.url)
        await catalog.refresh().value
        let themes = catalog.themes
        #expect(catalog.issues.isEmpty)
        #expect(themes.map(\.id) == ["tinycast", "tokyo-night", "osaka-jade", "gruvbox", "catppuccin"])
        for theme in themes.dropFirst() {
            #expect(theme.colors["textPrimary"] != nil)
            #expect(theme.base == .dark)
        }
    }

    @Test func externalChangesBecomeVisibleOnRefresh() async throws {
        let scratch = try ScratchDirectory()
        let folder = scratch.url.appending(path: "themes")
        let catalog = ColorThemeCatalog(folder: folder)
        await catalog.refresh().value
        let source = scratch.url.appending(path: "source.json")
        let link = folder.appending(path: "active.json")
        try Self.document("First").write(to: source)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        #expect(!catalog.themes.contains { $0.id == "active" })
        await catalog.refresh().value
        catalog.select("active")
        #expect(catalog.themes.last?.name == "First")

        try Self.document(String(repeating: "a", count: 257)).write(to: source, options: .atomic)
        #expect(catalog.themes.last?.name == "First")
        await catalog.refresh().value
        #expect(!catalog.themes.contains { $0.id == "active" })
        let error = ColorThemeImportError.nameTooLong(String(repeating: "a", count: 20) + "…")
        #expect(catalog.issues["active.json"] == error.localizedDescription)

        try Self.document("Fixed").write(to: source)
        await catalog.refresh().value
        #expect(catalog.themes.last?.name == "Fixed")
        #expect(catalog.issues.isEmpty)
        try FileManager.default.removeItem(at: link)
        await catalog.refresh().value
        #expect(!catalog.themes.contains { $0.id == "active" })
        #expect(catalog.issues["active.json"] != nil)
    }

    @Test func launchLoadsValidThemesSilentlyAndUserActionsReportSkippedFiles() async throws {
        let scratch = try ScratchDirectory()
        let folder = scratch.url.appending(path: "themes")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: folder.appending(path: "broken.json"))
        try Self.document("Jade").write(to: folder.appending(path: "jade.json"))
        let catalog = ColorThemeCatalog(folder: folder)

        await catalog.refresh(reportIssues: false).value
        #expect(catalog.themes.contains { $0.id == "jade" })
        #expect(!catalog.themes.contains { $0.id == "broken" })
        #expect(catalog.completedUserScans == 0)
        #expect(catalog.issues.isEmpty)

        await catalog.refresh().value
        #expect(catalog.completedUserScans == 1)
        #expect(Set(catalog.issues.keys) == ["broken.json"])

        let source = scratch.url.appending(path: "added.json")
        try Self.document("Added").write(to: source)
        #expect(try await catalog.install(from: source, replacing: false) == "added")
        #expect(catalog.completedUserScans == 2)
        #expect(Set(catalog.issues.keys) == ["broken.json"])
    }

    @Test func oneScanLoadsEveryValidFileAndIdentifiesEveryFailure() async throws {
        let scratch = try ScratchDirectory()
        let folder = scratch.url
        let catalog = ColorThemeCatalog(folder: folder)
        try Self.document("First").write(to: folder.appending(path: "a.json"))
        try Data("{".utf8).write(to: folder.appending(path: "b.json"))
        let longName = String(repeating: "🌙", count: 257)
        try Self.document(longName).write(to: folder.appending(path: "c.JSON"))
        try Self.document("Last").write(to: folder.appending(path: "d.json"))

        await catalog.refresh().value
        #expect(catalog.themes.suffix(2).map(\.id) == ["a", "d"])
        #expect(Set(catalog.issues.keys) == ["b.json", "c.JSON"])
        let reason = try #require(catalog.issues["c.JSON"])
        let message = ColorThemeImportError.description(filename: "c.JSON", reason: reason)
        #expect(message.contains("c.JSON") && message.contains(String(longName.prefix(20)) + "…"))
        #expect(!message.contains(longName))
        let longID = String(repeating: "x", count: 252)
        let truncated = ColorThemeImportError.description(filename: longID + ".json", reason: "invalid")
        #expect(truncated == String(longID.prefix(20)) + "…: invalid")
    }

    @Test func mixedCaseExtensionIsDiscoveredAndReplacedInPlace() async throws {
        let scratch = try ScratchDirectory()
        let folder = scratch.url.appending(path: "themes")
        let catalog = ColorThemeCatalog(folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let installed = folder.appending(path: "jade.JSON")
        try Self.document("Manual").write(to: installed)
        await catalog.refresh().value
        #expect(catalog.themes.last?.name == "Manual")

        let source = scratch.url.appending(path: "jade.json")
        try Self.document("Imported").write(to: source)
        await #expect(throws: ColorThemeImportError.alreadyExists) {
            try await catalog.install(from: source, replacing: false)
        }
        #expect(try await catalog.install(from: source, replacing: true) == "jade")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["jade.JSON"])
        #expect(catalog.themes.last?.name == "Imported")
        if !Self.caseSensitiveScratchVolume {
            let differentlyCasedSource = scratch.url.appending(path: "JADE.json")
            try Self.document("Replacement").write(to: differentlyCasedSource)
            #expect(try await catalog.install(from: differentlyCasedSource, replacing: true) == "jade")
            #expect(catalog.themes.last?.name == "Replacement")
            #expect(catalog.themes.last?.id == "jade")
        }
    }

    @Test(.enabled(if: caseSensitiveScratchVolume, "Separate extension spellings need a case-sensitive volume"))
    func duplicateExtensionsPreferTheFirstValidPalette() async throws {
        let scratch = try ScratchDirectory()
        let catalog = ColorThemeCatalog(folder: scratch.url)
        let canonical = scratch.url.appending(path: "jade.json")
        let alternate = scratch.url.appending(path: "jade.JSON")
        try Self.document("Upper").write(to: alternate)
        try Self.document("Canonical").write(to: canonical)
        await catalog.refresh().value
        #expect(catalog.themes.filter { $0.id == "jade" }.map(\.name) == ["Canonical"])
        #expect(Set(catalog.issues.keys) == ["jade.JSON"])

        try Data("{".utf8).write(to: canonical)
        await catalog.refresh().value
        #expect(catalog.themes.filter { $0.id == "jade" }.map(\.name) == ["Upper"])
        #expect(Set(catalog.issues.keys) == ["jade.json"])
    }

    nonisolated private static let caseSensitiveScratchVolume =
        (try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
        .volumeSupportsCaseSensitiveNames == true

    @Test func importCopiesTheFileAndRefreshesOtherThemes() async throws {
        let scratch = try ScratchDirectory()
        let folder = scratch.url.appending(path: "themes")
        let catalog = ColorThemeCatalog(folder: folder)
        await catalog.refresh().value
        try Self.document("Other").write(to: folder.appending(path: "other.json"))
        let source = scratch.url.appending(path: "added.json")
        let document = Self.document("Added")
        try document.write(to: source)
        #expect(try await catalog.install(from: source, replacing: false) == "added")
        try FileManager.default.removeItem(at: source)
        #expect(try Data(contentsOf: folder.appending(path: "added.json")) == document)
        #expect(catalog.themes.suffix(2).map(\.id) == ["added", "other"])
    }

    @Test(arguments: ["tinycast", "OSAKA-JADE", "Tokyo-Night"])
    func importCannotShadowBuiltInThemes(_ id: String) async throws {
        let scratch = try ScratchDirectory()
        let source = scratch.url.appending(path: id + ".json")
        try Self.document("Custom").write(to: source)
        let catalog = ColorThemeCatalog(folder: scratch.url.appending(path: "themes"))
        await #expect(throws: ColorThemeImportError.reservedName) {
            try await catalog.install(from: source, replacing: true)
        }
    }

    private static func document(_ name: String, color: String = "#ABCDEF") -> Data {
        Data(#"{"version":1,"name":"\#(name)","colors":{"dark":{"textPrimary":"\#(color)"}}}"#.utf8)
    }
}

import Foundation

struct ThemeRGBA: Codable, Equatable, Sendable {
    private let rgba: UInt32
    var red: Double { Double(rgba >> 24) / 255 }
    var green: Double { Double((rgba >> 16) & 255) / 255 }
    var blue: Double { Double((rgba >> 8) & 255) / 255 }
    var alpha: Double { Double(rgba & 255) / 255 }

    init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.first == "#", digits.count == 6 || digits.count == 8,
            digits.allSatisfy({ $0.isASCII && $0.isHexDigit }), let value = UInt32(digits, radix: 16)
        else { return nil }
        rgba = digits.count == 6 ? value << 8 | 255 : value
    }
}

struct ColorTheme: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    enum Base: String, Codable, Sendable { case dark, light }

    let base: Base
    let colors: [String: ThemeRGBA]

    static let defaultTheme = Self(id: "tinycast", name: "Default", base: .dark, colors: [:])
    static let presetIDs = ["tokyo-night", "osaka-jade", "gruvbox", "catppuccin"]

    static let maximumNameLength = 256

    static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.first != "." && !id.contains("/") && !id.contains(":")
            && !id.contains(where: { $0.isNewline || $0.asciiValue == 0 })
            && (id + ".json").count <= maximumNameLength
    }

    static func isReservedID(_ id: String) -> Bool {
        ([defaultTheme.id] + presetIDs).contains(id.lowercased())
    }

    static func parse(_ data: Data, id: String) throws -> Self {
        guard let document = try? JSONSerialization.jsonObject(with: data) else {
            throw ColorThemeImportError.invalidDocument
        }
        let json = SettingsFileJSON(jsonObject: document)
        guard let version = json["version"]?.int, [1, 2].contains(version) else {
            throw ColorThemeImportError.invalidField("version")
        }
        let fields: Set<String> = ["version", "name", "colors"]
        try checkKeys(json, allowed: version == 1 ? fields : fields.union(["base"]), path: "")
        guard let rawName = json["name"]?.string else { throw ColorThemeImportError.invalidField("name") }
        guard rawName.count <= maximumNameLength else {
            throw ColorThemeImportError.nameTooLong(ColorThemeImportError.preview(rawName))
        }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ColorThemeImportError.invalidField("name") }
        guard let colors = json["colors"] else { throw ColorThemeImportError.invalidField("colors") }
        if version == 2 {
            let base: Base
            if let value = json["base"] {
                guard let raw = value.string, let parsed = Base(rawValue: raw) else {
                    throw ColorThemeImportError.invalidField("base")
                }
                base = parsed
            } else { base = .dark }
            return try Self(id: id, name: name, base: base, colors: palette(colors, path: "colors"))
        }
        // Earlier files paired two palettes. Prefer the original dark palette when both exist.
        try checkKeys(colors, allowed: ["light", "dark"], path: "colors")
        let dark = try colors["dark"].map { try palette($0, path: "colors.dark") }
        let light = try colors["light"].map { try palette($0, path: "colors.light") }
        guard let fixed = dark ?? light else { throw ColorThemeImportError.invalidField("colors") }
        return Self(id: id, name: name, base: dark == nil ? .light : .dark, colors: fixed)
    }

    private static func checkKeys(_ value: SettingsFileJSON, allowed: Set<String>, path: String) throws {
        guard let members = value.members else {
            throw ColorThemeImportError.invalidField(path.isEmpty ? "JSON" : path)
        }
        if let unknown = members.first(where: { !allowed.contains($0.key) }) {
            throw ColorThemeImportError.invalidField(path.isEmpty ? unknown.key : "\(path).\(unknown.key)")
        }
    }

    private static func palette(_ colors: SettingsFileJSON, path: String) throws -> [String: ThemeRGBA] {
        guard let members = colors.members else { throw ColorThemeImportError.invalidField(path) }
        var palette: [String: ThemeRGBA] = [:]
        for member in members {
            guard let token = ThemeColorToken(rawValue: member.key), let hex = member.value.string,
                let color = ThemeRGBA(hex: hex)
            else { throw ColorThemeImportError.invalidField("\(path).\(member.key)") }
            palette[token.rawValue] = color
        }
        return palette
    }
}

enum ColorThemeImportError: LocalizedError, Equatable {
    case alreadyExists
    case reservedName
    case invalidField(String)
    case invalidFile
    case invalidDocument
    case filenameTooLong
    case nameTooLong(String)

    static func preview(_ name: String) -> String {
        name.count > ColorTheme.maximumNameLength ? String(name.prefix(20)) + "…" : name
    }

    static func description(filename: String, reason: String) -> String {
        filename.isEmpty ? reason : "\(preview(filename)): \(reason)"
    }

    var errorDescription: String? {
        switch self {
        case .alreadyExists: String(localized: "A theme with this filename already exists.")
        case .reservedName: String(localized: "Choose a filename different from a built-in theme.")
        case .invalidField(let field): String(localized: "Invalid theme field: \(field)")
        case .invalidFile: String(localized: "Choose a JSON theme file.")
        case .invalidDocument: String(localized: "The theme file is invalid or incomplete.")
        case .filenameTooLong:
            String(localized: "The theme filename is too long. Use 256 characters or fewer, including the extension.")
        case .nameTooLong(let name):
            String(localized: "The theme name is too long. Use 256 characters or fewer.") + " (\(name))"
        }
    }
}

enum ThemeColorToken: String, CaseIterable, Sendable {
    case panelScrim
    case dialogDimming
    case findMatch
    case findCurrent
    case findCurrentInk
    case tooltipShadow
    case selection
    case rowHover
    case emojiCell
    case emojiHoverBorder
    case emojiSelectionBorder
    case emojiInnerBorder
    case menuHover
    case separator
    case controlSurface
    case controlHover
    case controlPressed
    case compactShortcutSelectionTint
    case compactShortcutSelectedInk
    case border
    case textPrimary
    case textSecondary
    case textTertiary
    case menuSymbol
    case noteText
    case iconPlaceholder
    case cardFill
    case cardStroke
    case layoutPreviewWindow
    case layoutPreviewWindowSelected
    case layoutPreviewGround
    case roomPreviewDim
    case roomCardFill
    case roomCardStroke
    case roomCardShadow
    case roomCardDot
    case searchFlash
    case dropGuide
    case dropGuideArmed
    case primaryAction
    case destructive
    case success
    case warning
    case composerSend
    case composerSendInk
    case windowSurface
    case dropTarget
    case progress
    case terminalSurface
    case syntaxKeyword = "syntax.keyword"
    case syntaxString = "syntax.string"
    case syntaxNumber = "syntax.number"
    case syntaxComment = "syntax.comment"
    case syntaxType = "syntax.type"
    case syntaxFunction = "syntax.function"
    case syntaxConstant = "syntax.constant"
    case syntaxAttribute = "syntax.attribute"
    case syntaxProperty = "syntax.property"
    case syntaxInserted = "syntax.inserted"
    case syntaxDeleted = "syntax.deleted"
}

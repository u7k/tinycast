import Foundation

enum AppearanceThemeMigration {
    /// Records Default as the palette for an installation that already saved a color mode.
    /// The original `appearance` value remains the source of its System, Light or Dark selection.
    ///
    /// Introduced with color themes (unreleased, following v0.18.0-beta.151).
    /// - Warning: Deprecated as of Tinycast 1.0.0. Remove after its first stable release per docs/migrations.md.
    static func run(defaults: UserDefaults, domain: String?) {
        let paletteKey = AppSettingsKey.colorTheme.rawValue
        guard let domain, let values = defaults.persistentDomain(forName: domain),
            values[paletteKey] == nil, let mode = values[AppSettingsKey.appearance.rawValue] as? String,
            AppAppearance(rawValue: mode) != nil
        else { return }
        defaults.set(ColorTheme.defaultTheme.id, forKey: paletteKey)
    }
}

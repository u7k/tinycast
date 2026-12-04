import Foundation
import Testing

@testable import Tinycast

@MainActor
struct AppearanceThemeMigrationTests {
    @Test(arguments: AppAppearance.allCases)
    func aSavedModeBecomesTheDefaultPalettesMode(_ mode: AppAppearance) throws {
        let store = try ScratchDefaults()
        store.defaults.set(mode.rawValue, forKey: "appearance")
        AppearanceThemeMigration.run(defaults: store.defaults, domain: store.name)
        #expect(store.defaults.persistentDomain(forName: store.name)?["colorTheme"] as? String == "tinycast")
        let settings = AppSettings(defaults: store.defaults, domain: store.name)
        #expect(settings.appearance == mode)
        #expect(settings.colorTheme == "tinycast")
        settings.colorTheme = "osaka-jade"
        AppearanceThemeMigration.run(defaults: store.defaults, domain: store.name)
        #expect(store.defaults.string(forKey: "colorTheme") == "osaka-jade")
        #expect(store.defaults.string(forKey: "appearance") == mode.rawValue)
    }

    @Test(arguments: [nil, "unknown"] as [String?])
    func absentAndInvalidModesDoNotCreateAPreference(_ mode: String?) throws {
        let store = try ScratchDefaults()
        if let mode { store.defaults.set(mode, forKey: "appearance") }
        AppearanceThemeMigration.run(defaults: store.defaults, domain: store.name)
        #expect(store.defaults.persistentDomain(forName: store.name)?["colorTheme"] == nil)
    }
}

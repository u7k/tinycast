import SwiftUI

extension EnvironmentValues {
    /// The palette used to resolve semantic colors in this view hierarchy.
    @Entry var colorTheme = ColorTheme.defaultTheme
}

/// A shape style that resolves a semantic color against the palette in the environment.
struct ThemeColorStyle: ShapeStyle, Hashable {
    /// The key for the color in a theme’s palette.
    let token: ThemeColorToken
    /// The color to use when the palette omits the token.
    let fallback: Color

    /// Returns the palette’s sRGB color for the token, including its opacity.
    ///
    /// When the token is absent, the Default theme resolves the fallback in the current
    /// environment. A named theme resolves it using the theme’s base light or dark appearance.
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let theme = environment.colorTheme
        guard let rgba = theme.colors[token.rawValue] else {
            var base = environment
            if theme.id != ColorTheme.defaultTheme.id { base.colorScheme = theme.base == .light ? .light : .dark }
            return fallback.resolve(in: base)
        }
        return Color(.sRGB, red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
            .resolve(in: environment)
    }
}

/// Observable storage for the active palette and its reusable AppKit colors.
@MainActor @Observable
private final class ThemeColorProjection {
    /// The palette that hosting roots pass to their SwiftUI descendants.
    var theme = ColorTheme.defaultTheme
    /// AppKit colors cached for the active palette. Cache reads and writes do not invalidate views.
    @ObservationIgnored var nativeColors: [Color: NSColor] = [:]
}

extension Theme.Colors {
    /// The shared state used by SwiftUI hosting roots and AppKit color providers.
    @MainActor private static let projection = ThemeColorProjection()

    /// The active palette, initially the Default theme.
    @MainActor static var current: ColorTheme { projection.theme }

    /// Makes a palette active and discards AppKit colors cached for the previous palette.
    ///
    /// Applying the same palette again preserves the cache.
    @MainActor static func apply(_ theme: ColorTheme) {
        guard projection.theme != theme else { return }
        projection.nativeColors.removeAll(keepingCapacity: true)
        projection.theme = theme
    }

    /// Returns an AppKit color that uses the specified palette.
    ///
    /// For a named theme, the returned color captures the palette and resolves against
    /// AppKit’s appearance at draw time. Request a new color after changing palettes.
    ///
    /// - Parameters:
    ///   - color: The SwiftUI color to resolve.
    ///   - theme: The palette to use. Defaults to the active palette.
    @MainActor static func native(_ color: Color, in theme: ColorTheme = current) -> NSColor {
        guard theme != .defaultTheme else { return NSColor(color) }
        if theme == current, let hit = projection.nativeColors[color] { return hit }
        let result = NSColor(name: nil) { appearance in
            var environment = EnvironmentValues()
            environment.colorTheme = theme
            environment.colorScheme = appearance.isDark ? .dark : .light
            return NSColor(Color(color.resolve(in: environment)))
        }
        if theme == current { projection.nativeColors[color] = result }
        return result
    }

    /// Creates a color that looks up a token in the environment each time SwiftUI resolves it.
    ///
    /// - Parameters:
    ///   - token: The semantic color to look up.
    ///   - fallback: The color to use when the theme has no entry for the token.
    static func themed(_ token: ThemeColorToken, _ fallback: Color) -> Color {
        Color(ThemeColorStyle(token: token, fallback: fallback))
    }
}

/// A modifier that supplies the active palette to a SwiftUI view hierarchy.
private struct ThemeColorScope: ViewModifier {
    /// Places the active palette in the content’s environment.
    func body(content: Content) -> some View {
        content.environment(\.colorTheme, Theme.Colors.current)
    }
}

extension View {
    /// Supplies Tinycast’s active color theme to a view hierarchy.
    ///
    /// Use this modifier on the root view of a new hosting controller so its descendants
    /// resolve semantic colors using the active palette.
    ///
    /// ```swift
    /// let controller = NSHostingController(rootView: detail.motionScope().themeScope())
    /// ```
    func themeScope() -> some View { modifier(ThemeColorScope()) }
}

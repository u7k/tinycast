import AppKit
import Observation

/// The window flags `NSHostingController` can't bridge; SwiftUI owns the toolbar and its title.
@MainActor
final class SettingsWindowChrome: WindowChrome {
    private var themeUpdates: Task<Void, Never>?

    isolated deinit { themeUpdates?.cancel() }

    func install(in window: NSWindow) {
        // All three together are what puts the title inline and leading rather than centred.
        window.titleVisibility = .visible
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = false
        // `.automatic` draws a hairline once content scrolls under the bar, splitting the surface.
        window.titlebarSeparatorStyle = .none
        let nativeBackground = window.backgroundColor
        themeUpdates = Task { [weak window] in
            for await theme in Observations({ Theme.Colors.current }) {
                guard let window else { return }
                let themed = theme.id != ColorTheme.defaultTheme.id
                window.backgroundColor = themed
                    ? Theme.Colors.native(Theme.Colors.panelScrim, in: theme).withAlphaComponent(1)
                    : nativeBackground
            }
        }
        // Stock Settings isn't dragged by its content — a drag on a `Form` shouldn't move the window.
        window.isMovableByWindowBackground = false
    }
}

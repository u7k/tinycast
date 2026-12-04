import SwiftUI

/// A SwiftUI split, not `NSSplitViewController`: only its sidebar gives `.searchable` a soft edge.
struct SettingsRootView: View {
    @Environment(SettingsNavigationState.self) private var navigation

    @Environment(\.colorTheme) private var colorTheme

    var body: some View {
        let themed = colorTheme.id != ColorTheme.defaultTheme.id
        NavigationSplitView {
            SettingsSidebarView()
                .background { if themed { Theme.Colors.panelScrim.opacity(0.75).ignoresSafeArea(edges: .top) } }
                // Ahead of the width: applied after it, the column shrinks to AppKit's default.
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(
                    min: Theme.Size.settingsSidebar, ideal: Theme.Size.settingsSidebar,
                    max: Theme.Size.settingsSidebar)
        } detail: {
            SettingsDetailView()
                .frame(minWidth: Theme.Size.settingsDetailMinimum)
                .background { if themed { Theme.Colors.panelScrim.ignoresSafeArea(edges: .top) } }
        }
        .foregroundColor(themed ? Theme.Colors.labelPrimary : nil)
        // Native menu buttons resolve their tint outside this SwiftUI theme environment.
        .tint(themed ? Color(nsColor: Theme.Colors.native(Theme.Colors.primaryAction, in: colorTheme)) : nil)
        .navigationTitle(navigation.tab.title)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                ControlGroup {
                    Button("Back", systemImage: "chevron.backward") { navigation.goBack() }
                        .disabled(!navigation.canGoBack)
                    Button("Forward", systemImage: "chevron.forward") { navigation.goForward() }
                        .disabled(!navigation.canGoForward)
                }
                .controlGroupStyle(.navigation)
            }
        }
    }
}

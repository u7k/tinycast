import SwiftUI
import UniformTypeIdentifiers

struct ColorThemeSettingsRow: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MainAppLink.self) private var mainApp
    @SceneStorage("settings.lastDefaultAppearance") private var sceneMode: AppAppearance?
    @State private var choosing = false
    @State private var busy = false
    @State private var replacement: URL?
    @State private var confirming = false
    @State private var problem: String?
    @State private var importError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            let defaultMode = sceneMode ?? settings.appearance
            let themes = mainApp.status.colorThemes
            let selected = themes.first { $0.id == settings.colorTheme } ?? .defaultTheme
            let usesDefault = selected.id == ColorTheme.defaultTheme.id
            LabeledContent {
                let title = usesDefault
                    ? String(localized: "Default (\(defaultMode.title))")
                    : menuTitle(selected.name)
                ThemeMenuButton(
                    title: title, fullTitle: usesDefault ? title : selected.name,
                    image: usesDefault ? nil : swatchImage(colors(for: selected)),
                    tint: usesDefault ? nil : Theme.Colors.native(Theme.Colors.primaryAction, in: selected)
                ) {
                    Section {
                        ForEach(AppAppearance.allCases) { mode in
                            Toggle(isOn: Binding(
                                get: { usesDefault && defaultMode == mode },
                                set: { _ in
                                    sceneMode = mode
                                    settings.appearance = mode
                                    settings.colorTheme = ColorTheme.defaultTheme.id
                                    problem = nil
                                }
                            )) {
                                Label {
                                    Text(mode.title)
                                } icon: {
                                    Image(nsImage: swatchImage(Theme.Colors.appearanceSwatch(mode)))
                                }
                                .labelStyle(.titleAndIcon)
                            }
                        }
                    } header: {
                        Text("Default").font(.headline)
                    }
                    Section {
                        ForEach(themes.filter { ColorTheme.presetIDs.contains($0.id) }) { theme in
                            option(theme, selected: selected)
                        }
                    } header: {
                        Text("Other").font(.headline)
                    }
                    let installed = themes.filter { !ColorTheme.isReservedID($0.id) }
                    if !installed.isEmpty {
                        Section {
                            ForEach(installed) { theme in option(theme, selected: selected) }
                        } header: {
                            Text("Custom").font(.headline)
                        }
                    }
                    Divider()
                    Button("Add Custom Theme…") { choosing = true }
                    Button("Open Themes Folder") {
                        Task {
                            do { try await mainApp.openColorThemesFolder() } catch {
                                problem = error.localizedDescription
                            }
                        }
                    }
                    Button {
                        mainApp.send(.refreshColorThemes)
                    } label: {
                        Label {
                            Text("Refresh Themes")
                        } icon: {
                            Image(systemName: "arrow.clockwise")
                                .symbolRenderingMode(.monochrome)
                                .foregroundStyle(.primary)
                        }
                    }
                    .tint(.primary)
                    .labelStyle(.titleAndIcon)
                }
                .disabled(busy)
            } label: {
                SettingsRowTitle(.generalAppearance, "Appearance")
            }
            if let problem {
                Text(verbatim: problem).font(.caption).textSelection(.enabled)
            }
        }
        .onChange(of: settings.appearance, initial: true) { _, mode in
            // Config edits and restored backups also set the remembered Default mode.
            sceneMode = mode
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json]) { result in
            do { install(try result.get(), replacing: false) } catch {
                let failure = error as NSError
                if failure.domain != NSCocoaErrorDomain || failure.code != NSUserCancelledError {
                    importError = error.localizedDescription
                }
            }
        }
        .alert("Invalid Theme File", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: importError ?? "")
        }
        .confirmationDialog(
            "Replace existing theme?", isPresented: $confirming, presenting: replacement
        ) { url in
            Button("Replace", role: .destructive) { install(url, replacing: true) }
            Button("Cancel", role: .cancel) { replacement = nil }
        } message: { url in
            Text(verbatim: url.lastPathComponent)
        }
    }

    /// AppKit takes a plain title from the menu item, so its text must already fit the menu font.
    private func menuTitle(_ name: String) -> String {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.menuFont(ofSize: 0)]
        let width = Theme.Size.settingsThemeNameMaxWidth
        func fits(_ text: String) -> Bool { (text as NSString).size(withAttributes: attributes).width <= width }
        guard !fits(name) else { return name }
        var low = 0
        var high = name.count
        while low < high {
            let mid = (low + high + 1) / 2
            if fits(String(name.prefix(mid)) + "…") { low = mid } else { high = mid - 1 }
        }
        return String(name.prefix(low)) + "…"
    }

    private func option(_ theme: ColorTheme, selected: ColorTheme) -> some View {
        Toggle(isOn: Binding(get: { selected.id == theme.id }, set: { _ in
            settings.colorTheme = theme.id
            problem = nil
        })) {
            Label {
                Text(verbatim: menuTitle(theme.name))
            } icon: {
                Image(nsImage: swatchImage(colors(for: theme)))
            }
            .labelStyle(.titleAndIcon)
            .accessibilityLabel(Text(verbatim: theme.name))
            .help(Text(verbatim: theme.name))
        }
    }

    @Environment(\.self) private var environment

    private func colors(for theme: ColorTheme) -> [NSColor] {
        var preview = environment
        preview.colorTheme = theme
        return [Theme.Colors.selection, Theme.Colors.textPrimary, Theme.Colors.primaryAction]
            .map { NSColor(Color($0.resolve(in: preview))) }
    }

    private func swatchImage(_ colors: [NSColor]) -> NSImage {
        let diameter: CGFloat = 12
        let gap: CGFloat = 2
        let size = NSSize(width: 3 * diameter + 2 * gap, height: diameter)
        return NSImage(size: size, flipped: false) { _ in
            for (index, color) in colors.enumerated() {
                let dot = NSRect(x: CGFloat(index) * (diameter + gap), y: 0, width: diameter, height: diameter)
                color.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
            return true
        }
    }

    private func install(_ url: URL, replacing: Bool) {
        guard !busy else { return }
        busy = true
        problem = nil
        Task {
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
                busy = false
            }
            do {
                if try await mainApp.importColorTheme(from: url, replacing: replacing) {
                    replacement = nil
                } else {
                    replacement = url
                    confirming = true
                }
            } catch {
                importError = ColorThemeImportError.description(
                    filename: url.lastPathComponent, reason: error.localizedDescription)
            }
        }
    }
}

/// The open menu and its closed button have independent widths.
private struct ThemeMenuButton<Content: View>: NSViewRepresentable {
    let title: String
    let fullTitle: String
    let image: NSImage?
    let tint: NSColor?
    @ViewBuilder let content: Content

    @MainActor final class Coordinator: NSObject {
        var content: Content
        init(_ content: Content) { self.content = content }

        @objc func willOpen(_ notice: Notification) {
            guard let button = notice.object as? NSPopUpButton else { return }
            let menu = NSHostingMenu(rootView: content)
            menu.minimumWidth = Theme.Size.settingsThemeMenuMinWidth
            button.menu = menu
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(content) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: true)
        if let cell = button.cell as? NSPopUpButtonCell {
            cell.usesItemFromMenu = false
            cell.menuItem = NSMenuItem()
        }
        button.imagePosition = .imageLeading
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.willOpen(_:)),
            name: NSPopUpButton.willPopUpNotification, object: button)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.content = content
        if let item = (button.cell as? NSPopUpButtonCell)?.menuItem {
            item.title = title
            item.attributedTitle = tint.map { NSAttributedString(string: title, attributes: [.foregroundColor: $0]) }
            item.image = image
            button.invalidateIntrinsicContentSize()
        }
        button.bezelColor = tint
        button.setAccessibilityLabel(fullTitle)
        button.toolTip = fullTitle
        button.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}

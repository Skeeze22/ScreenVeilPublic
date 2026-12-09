import SwiftUI

private enum SettingsTab: String {
    case general, shortcuts, about
    case presets = "saved_presets"
}

struct SettingsView: View {
    @EnvironmentObject private var runtime: ApplicationRuntime
    @State private var selection: SettingsTab = .general
    var body: some View {
        TabView(selection: $selection) {
            GeneralSettingsView(settings: runtime.settings)
                .tabItem { Label(String(localized: "General"), systemImage: "gear") }.tag(SettingsTab.general)
            SavedPresetsSettingsView()
                .tabItem { Label(String(localized: "Saved_presets"), systemImage: "square.3.layers.3d.top.filled") }.tag(SettingsTab.presets)
            ShortcutsSettingsView(settings: runtime.settings)
                .tabItem { Label(String(localized: "Shortcuts"), systemImage: "command") }.tag(SettingsTab.shortcuts)
            AboutSettingsView()
                .tabItem { Label(String(localized: "About"), systemImage: "info.bubble") }.tag(SettingsTab.about)
        }
        .frame(minWidth: 680, minHeight: 480).accessibilityIdentifier("settings.tabs")
        .onAppear {
            AppAnalytics.shared.startSettingsSession(initialTab: selection.rawValue)
            AppAnalytics.shared.reportSettingsTabOpened(name: selection.rawValue)
        }
        .onChange(of: selection) {
            AppAnalytics.shared.updateSettingsSessionCurrentTab(selection.rawValue)
            AppAnalytics.shared.reportSettingsTabOpened(name: selection.rawValue)
        }
        .onDisappear { AppAnalytics.shared.endSettingsSession(selectedTab: selection.rawValue, closeReason: "window_closed") }
    }
}

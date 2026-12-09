import SwiftUI
import AppKit

/// Только отображение меню
struct StartMenuView: View {
    @ObservedObject var model: MainMenuViewModel

    var body: some View {
        VStack {
            Text(String(localized: "app_name"))
            Text(String(localized: "Panel_management"))
            Menu(String(localized: "Select_saved_preset")) {
                ForEach(model.presets) { preset in
                    Button(preset.name) { Task { await model.load(number: preset.number, trigger: "menu") } }
                }
            }
            Button(String(localized: "Show_all_active_panels")) { model.handle(.show, trigger: "menu") }
            Button(String(localized: "Hide_all_active_panels")) { model.handle(.hide, trigger: "menu") }
            Button(model.settings.controlsVisible ? String(localized: "Hide_ui_on_panels") : String(localized: "show_ui_on_panels")) {
                model.handle(.toggleControls, trigger: "menu")
            }
            Button(model.settings.movementLocked ? String(localized: "Unlock_panels_movement") : String(localized: "Lock_panels_movement")) {
                model.handle(.toggleMovementLock, trigger: "menu")
            }
            Menu(String(localized: "Save_panels_positions")) {
                Button(String(localized: "Fast_save")) { model.handle(.saveFast, trigger: "menu") }
                Button(String(localized: "Save_by_name")) { model.handle(.saveNamed, trigger: "menu") }
            }
            Menu(String(localized: "Next_screen")) {
                ForEach(model.displays) { display in Button(display.name) { model.move(to: display.id) } }
            }
            Button(String(localized: "Close_all_panels")) { model.handle(.closeAll, trigger: "menu") }
            Divider()
            Text(String(localized: "Fast_Panel_management"))
            Menu(String(localized: "Add_static_panel")) { panelButtons(dynamic: false) }
            Menu(String(localized: "Add_dynamic_panel")) { panelButtons(dynamic: true) }
            Divider()
            if !model.isPro {
                Button(String(localized: "Buy_pro_subscroption")) { model.openPaywall(source: "start_menu_cta") }
            }
            SettingsLink { Text(String(localized: "Settings")) }
            Button(String(localized: "Instructions")) { model.openInstructions() }
            Divider()
            Button(String(localized: "Report_Bug")) {
                guard let mail = NSSharingService(named: .composeEmail) else { return }
                mail.recipients = ["support@arffis.com"]; mail.subject = "ScreenVeil bug report"
                mail.perform(withItems: [""])
            }
            Button(String(localized: "Exit")) { NSApp.terminate(nil) }
        }
        .padding()
        .frame(width: 300)
        .onAppear { model.menuPresented() }
    }

    @ViewBuilder private func panelButtons(dynamic: Bool) -> some View {
        ForEach(PanelType.allCases.filter { $0.isDynamic == dynamic }, id: \.self) { type in
            Button(type.localizedTitle) { Task { await model.add(type: type, trigger: "menu") } }
        }
    }
}

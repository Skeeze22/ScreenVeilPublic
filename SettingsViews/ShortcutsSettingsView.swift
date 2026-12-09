import SwiftUI
import SwiftData
import KeyboardShortcuts

struct ShortcutsSettingsView: View {
    @ObservedObject var settings: AppSettings
    @Query(sort: \PresetData.number) private var presets: [PresetData]
    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack{
                Text(String(localized: "All_settings_shortcuts", comment: "Общие настройки"))
                    .padding(.vertical, 10)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                Form {
                    KeyboardShortcuts.Recorder(String(localized: "Show_all_panels_with_dots", comment: "Показать все активные панели:"), name: .toggleAllPanelsOpen)
                    KeyboardShortcuts.Recorder(String(localized: "Hide_all_panels_with_dots", comment:"Спрятать все активные панели:"), name: .toggleAllPanelsClose)
                    KeyboardShortcuts.Recorder(String(localized: "Disable_enable_panels_with_dots", comment: "Отключить/включить элементы управления на панелях:"), name: .toggleAllButtons)
                    KeyboardShortcuts.Recorder(String(localized: "Lock_unlock_panels_movement_with_dots", comment: "Заблокировать/разблокировать перемещение панелей:"), name: .togglePanelsMovementLock)
                    KeyboardShortcuts.Recorder(String(localized: "Fast_save_with_dots", comment:"Быстрое сохранине панелей:"), name: .saveAllPanelsFast)
                    KeyboardShortcuts.Recorder(String(localized: "Save_by_name_with_dots", comment: "Сохранение панелей по названию:"), name: .saveAllPanelsWithName)
                    KeyboardShortcuts.Recorder(String(localized: "Close_all_panels_with_dots", comment: "Закрыть все панели:"), name: .closeAllPanels)
                }
                Divider()
                Text(String(localized: "Next_screen_shortucts", comment: "Перемещение всех панелей на экран"))
                    .padding(.vertical, 10)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                Form {
                    KeyboardShortcuts.Recorder(String(localized: "next_screen_one", comment:"Переместить на первый экран:"), name: .screen1)
                    KeyboardShortcuts.Recorder(String(localized: "next_screen_two", comment: "Переместить на второй экран:"), name: .screen2)
                    KeyboardShortcuts.Recorder(String(localized: "next_screen_three", comment: "Переместить на третий экран:"), name: .screen3)
                }
                Divider()
                Text(String(localized: "Open_preset_shortucts", comment: "Открыть настроенный пресет"))
                    .padding(.vertical, 10)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                Form {
                    ForEach(PresetShortcutSlot.allCases) { slot in
                        HStack {
                            KeyboardShortcuts.Recorder(slot.localizedTitle, name: slot.shortcutName)
                            Picker(String(localized: "Preset_for_shortcut"), selection: Binding<Int?>(
                                get: { settings.selectedPreset(slot: slot) },
                                set: { settings.assignPreset($0, to: slot) }
                            )) {
                                Text(String(localized: "No_preset")).tag(Int?.none)
                                ForEach(presets, id: \.number) { Text($0.name).tag(Int?.some($0.number)) }
                            }.labelsHidden().frame(minWidth: 150)
                        }
                    }
                }
                Divider()
                Text(String(localized: "Static_panels_shortcuts", comment: "Статичные панели"))
                    .padding(.vertical, 10)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                Form {
                    KeyboardShortcuts.Recorder(String(localized: "Black_panel_with_dots", comment: "Открыть новую черную панель:"), name: .black)
                    KeyboardShortcuts.Recorder(String(localized: "Glass_panel_with_dots", comment:"Открыть новую стеклянную панель:"), name: .glass)
                    KeyboardShortcuts.Recorder(String(localized: "Blur_panel_with_dots", comment:"открыть новую затемненную панель:"), name: .blur)
                    KeyboardShortcuts.Recorder(String(localized: "Color_panel_with_dots", comment:"Открыть новую цветную панель:"), name: .color)
                }
                Divider()
                Text(String(localized: "Dynamic_panels_shortcuts", comment:"Динамические панели"))
                    .padding(.vertical, 10)
                    .foregroundStyle(.secondary)
                    .font(.headline)
                Form {
                    KeyboardShortcuts.Recorder(String(localized: "Text_panel_with_dots", comment: "Открыть новую панель с текстом:"), name: .text)
                    KeyboardShortcuts.Recorder(String(localized: "Image_panel_with_dots", comment: "Открыть новую панель с картинкой:"), name: .image)
                    KeyboardShortcuts.Recorder(String(localized: "Video_panel_with_dots", comment: "Открыть новую панель с видео:"), name: .video)
                    KeyboardShortcuts.Recorder(String(localized: "Web_panel_with_dots", comment: "Открыть новую панель с веб-страницей:"), name: .web)
                    KeyboardShortcuts.Recorder(String(localized: "GIF_panel_with_dots", comment: "Открыть новую панель с GIF:"), name: .gif)
                }.padding(.bottom, 10)
            }
        }
    }
}

private extension PresetShortcutSlot {
    var localizedTitle: String {
        switch self {
        case .first: String(localized: "Open_first_preset")
        case .second: String(localized: "Open_second_preset")
        case .third: String(localized: "Open_third_preset")
        }
    }
    var shortcutName: KeyboardShortcuts.Name {
        switch self { case .first: .preset1; case .second: .preset2; case .third: .preset3 }
    }
}

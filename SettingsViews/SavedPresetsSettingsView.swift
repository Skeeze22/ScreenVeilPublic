import SwiftUI
import SwiftData

struct SavedPresetsSettingsView: View {
    @EnvironmentObject private var runtime: ApplicationRuntime
    @Environment(\.modelContext) private var context
    @Query(sort: \PresetData.number) private var presets: [PresetData]
    @Query private var panels: [PanelData]
    @State private var selection: Int?
    @State private var error: String?
    private var selected: PresetData? { presets.first { $0.number == selection } ?? presets.first }

    var body: some View {
        Group {
            if presets.isEmpty { ContentUnavailableView(String(localized: "Presets_empty"), systemImage: "square.stack") }
            else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading) {
                        List(selection: $selection) {
                            ForEach(presets, id: \.number) { preset in
                                Text(preset.name).tag(preset.number)
                                    .contextMenu { Button(String(localized: "Delete_preset"), role: .destructive) { delete(preset) } }
                            }
                        }.accessibilityLabel(String(localized: "Saved_presets")).accessibilityIdentifier("presets.list")
                        if let selected {
                            Button(String(localized: "Delete_preset"), role: .destructive) { delete(selected) }
                        }
                    }.frame(minWidth: 150, idealWidth: 180, maxWidth: 220)
                    Divider()
                    if let selected { PresetPanelsView(windows: runtime.windows, number: selected.number, panels: panels.filter { $0.presetId == selected.number }) }
                }
            }
        }.padding().errorAlert($error)
    }
    private func delete(_ preset: PresetData) {
        let number = preset.number
        do {
            for panel in panels where panel.presetId == number { runtime.windows.closePresetEditor(id: panel.id) }
            try PresetRepository.delete(number: number, in: context)
            if selection == number { selection = nil }
        } catch { self.error = error.localizedDescription }
    }
}

private struct PresetPanelsView: View {
    @ObservedObject var windows: AuxiliaryWindowCoordinator
    @Environment(\.modelContext) private var context
    let number: Int
    let panels: [PanelData]
    @State private var selection: UUID?
    @State private var error: String?
    private var ordered: [PanelData] { panels.sorted { $0.positionQueue < $1.positionQueue } }
    private var selected: PanelData? { ordered.first { $0.id == selection } ?? ordered.first }
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(String(localized: "All_panels_in_preset")).font(.headline)
                List(selection: $selection) {
                    ForEach(ordered, id: \.id) { Text($0.panelType.localizedTitle).tag($0.id) }
                }.accessibilityIdentifier("presets.panels.\(number)")
                if let selected {
                    Button(String(localized: "Panel_settings")) { windows.editPreset(selected, context: context) }
                    Button(String(localized: "Delete_panel"), role: .destructive) { delete(selected) }
                }
            }.frame(minWidth: 140)
            if let selected {
                let configuration = windows.previewSettings(for: selected)
                PanelContent(configuration: configuration)
                    .clipShape(RoundedRectangle(cornerRadius: configuration.cornerRadius))
                    .frame(width: 220, height: 230).allowsHitTesting(false).accessibilityHidden(true).id(selected.id)
            }
        }.errorAlert($error)
    }
    private func delete(_ panel: PanelData) {
        let id = panel.id
        do {
            windows.closePresetEditor(id: id)
            try PresetRepository.delete(panel: panel, in: context)
            if selection == id { selection = nil }
        } catch { self.error = error.localizedDescription }
    }
}

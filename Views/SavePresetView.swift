import SwiftUI

struct SavePresetView: View {
    @ObservedObject var model: SavePresetViewModel
    let onCancel: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Text(String(localized: "Save_preset_by_name_title")).font(.headline)
            TextField(String(localized: "Save_preset_by_name_textfield"), text: $model.name)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button(String(localized: "Save")) { Task { await model.save() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isSaving || model.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(String(localized: "Cancel"), action: onCancel).keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .errorAlert($model.errorMessage)
    }
}

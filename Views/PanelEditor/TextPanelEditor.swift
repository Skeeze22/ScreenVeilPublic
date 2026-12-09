import SwiftUI

struct TextPanelEditor: View {
    @Binding var value: TextPanelConfiguration
    @State private var fontPicker = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ColorPicker(String(localized: "Panel_color"), selection: $value.background)
            ColorPicker(String(localized: "Text_color"), selection: $value.foreground)
            Text(String(localized: "Text_alignment")).font(.caption)
            Picker(String(localized: "Text_alignment"), selection: $value.alignment) {
                Label(String(localized: "Align_leading"), systemImage: "text.alignleft").tag(TextAlignment.leading)
                Label(String(localized: "Align_center"), systemImage: "text.aligncenter").tag(TextAlignment.center)
                Label(String(localized: "Align_trailing"), systemImage: "text.alignright").tag(TextAlignment.trailing)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
            LabeledContent(String(localized: "Text_Size"), value: "\(value.size)")
            Slider(value: Binding(get: { Double(value.size) }, set: { value.size = Int($0) }), in: 5...140) {
                Text(String(localized: "Change_text_size"))
            }.labelsHidden().accessibilityValue("\(value.size)")
            Button { fontPicker = true } label: { Label(value.fontName, systemImage: "textformat") }
                .help(String(localized: "Select_font")).accessibilityLabel(String(localized: "Select_font"))
            TextEditor(text: $value.text).frame(minHeight: 150)
                .font(.custom(value.fontName, size: CGFloat(value.size)))
                .accessibilityLabel(String(localized: "Text_in_panel"))
        }
        .sheet(isPresented: $fontPicker) { FontSelectionView(selected: $value.fontName) }
    }
}

struct FontSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: String
    @State private var draft: String?
    private let families = NSFontManager.shared.availableFontFamilies
    init(selected: Binding<String>) { _selected = selected; _draft = State(initialValue: selected.wrappedValue) }
    var body: some View {
        VStack {
            Text(String(localized: "Fonts")).font(.headline)
            List(selection: $draft) {
                ForEach(families, id: \.self) { family in
                    Section(family) {
                        ForEach(names(in: family), id: \.self) { name in Text(name).font(.custom(name, size: 14)).tag(name) }
                    }
                }
            }.accessibilityIdentifier("editor.fonts")
            HStack {
                Button(String(localized: "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(String(localized: "Save")) { if let draft { selected = draft }; dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(minWidth: 360, minHeight: 400)
    }
    private func names(in family: String) -> [String] {
        NSFontManager.shared.availableMembers(ofFontFamily: family)?.compactMap { $0.first as? String } ?? []
    }
}

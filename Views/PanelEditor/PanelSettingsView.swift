import SwiftUI


@MainActor
struct PanelSettingsView: View {
    @StateObject private var editor: PanelEditSession
    @State private var errorMessage: String?
    let onClose: () -> Void

    init(editor: PanelEditSession, onClose: @escaping () -> Void) {
        _editor = StateObject(wrappedValue: editor)
        self.onClose = onClose
    }

    init(initial: PanelSettingsValues, onSave: @escaping (PanelSettingsValues) throws -> Void,
         onClose: @escaping () -> Void) {
        self.init(editor: PanelEditSession(initial: initial, apply: onSave), onClose: onClose)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editor.draft.content.type.localizedTitle).font(.title2).accessibilityAddTraits(.isHeader)
            Picker(String(localized: "Panel_level"), selection: $editor.draft.level) {
                ForEach(PanelWindowLevel.allCases, id: \.self) { Text($0.localizedTitle).tag($0) }
            }.accessibilityIdentifier("editor.level")
            LabeledContent(String(localized: "Current_corner_radius"), value: "\(Int(editor.draft.cornerRadius))")
            Slider(value: $editor.draft.cornerRadius, in: 0...20) {
                Text(String(localized: "Change_corner_radius_param"))
            }.labelsHidden().accessibilityValue("\(Int(editor.draft.cornerRadius))")
            PanelContentEditor(content: $editor.draft.content)
            HStack {
                Spacer()
                Button(String(localized: "Cancel")) { editor.cancel(); onClose() }.keyboardShortcut(.cancelAction)
                Button(String(localized: "Save")) {
                    do { try editor.commit(editor.draft); onClose() } catch { errorMessage = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).accessibilityIdentifier("editor.save")
            }
        }
        .padding(20).errorAlert($errorMessage)
    }
}

private struct PanelContentEditor: View {
    @Binding var content: PanelContentConfiguration

    var body: some View {
        Group {
            switch content {
            case .black, .glass: EmptyView()
            case .color(let color):
                ColorPicker(String(localized: "Panel_color"), selection: Binding(get: { color }, set: { content = .color($0) }))
            case .tint(let color, let opacity):
                ColorPicker(String(localized: "Panel_color"), selection: Binding(get: {
                    if case .tint(let current, _) = content { return current }; return color
                }, set: { newColor in
                    if case .tint(_, let currentOpacity) = content { content = .tint(color: newColor, opacity: currentOpacity) }
                }))
                Slider(value: Binding(get: {
                    if case .tint(_, let current) = content { return current }; return opacity
                }, set: { newOpacity in
                    if case .tint(let currentColor, _) = content { content = .tint(color: currentColor, opacity: newOpacity) }
                }), in: 0...1) {
                    Text(String(localized: "Opacity_of_blur"))
                }
            case .text(let value):
                TextPanelEditor(value: Binding(get: {
                    if case .text(let current) = content { return current }; return value
                }, set: { content = .text($0) }))
            case .image(let path):
                FileSourceEditor(path: Binding(get: { path }, set: { content = .image(path: $0) }), kind: .image)
            case .gif(let path):
                FileSourceEditor(path: Binding(get: { path }, set: { content = .gif(path: $0) }), kind: .gif)
            case .video(let source):
                VideoSourceEditor(source: Binding(get: { source }, set: { content = .video($0) }))
            case .web(let url):
                RemoteSourceEditor(url: Binding(get: { url }, set: { content = .web(url: $0) }))
            }
        }
    }
}

private struct FileSourceEditor: View {
    @Binding var path: String
    let kind: MediaFilePicker.Kind
    @State private var error: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(path.isEmpty ? String(localized: "File_not_selected") : path).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button(String(localized: "Select_file")) {
                Task { do { if let selection = try await MediaFilePicker.select(kind) { path = selection } } catch { self.error = error.localizedDescription } }
            }.accessibilityIdentifier("editor.selectFile")
        }.errorAlert($error)
    }
}

private struct RemoteSourceEditor: View {
    @Binding var url: String
    var body: some View {
        TextField(String(localized: "web_link"), text: $url).textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("editor.url")
    }
}

private struct VideoSourceEditor: View {
    @Binding var source: MediaSource?
    @State private var kind: MediaInputKind
    @State private var remote: String
    @State private var local: String

    init(source: Binding<MediaSource?>) {
        _source = source
        switch source.wrappedValue {
        case .remote(let url): _kind = State(initialValue: .link); _remote = State(initialValue: url.absoluteString); _local = State(initialValue: "")
        case .localFile(let path): _kind = State(initialValue: .file); _remote = State(initialValue: ""); _local = State(initialValue: path)
        case .invalidRemote(let value): _kind = State(initialValue: .link); _remote = State(initialValue: value); _local = State(initialValue: "")
        case nil: _kind = State(initialValue: .link); _remote = State(initialValue: ""); _local = State(initialValue: "")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(String(localized: "Select_enter_type"), selection: Binding(get: { kind }, set: {
                kind = $0; updateSource(kind: $0, remote: remote, local: local)
            })) {
                Text(String(localized: "Media_link")).tag(MediaInputKind.link)
                Text(String(localized: "Media_file")).tag(MediaInputKind.file)
            }.pickerStyle(.segmented)
            if kind == .link {
                RemoteSourceEditor(url: Binding(get: { remote }, set: {
                    remote = $0; updateSource(kind: kind, remote: $0, local: local)
                }))
            } else {
                FileSourceEditor(path: Binding(get: { local }, set: {
                    local = $0; updateSource(kind: kind, remote: remote, local: $0)
                }), kind: .video)
            }
        }
    }
    private func updateSource(kind: MediaInputKind, remote: String, local: String) {
        // Сохраняем некорректный сетевой адрес в черновике, чтобы Save мог объяснить ошибку
        source = kind == .file ? (local.isEmpty ? nil : .localFile(local)) :
            (remote.isEmpty ? nil : (MediaSource.remoteURL(remote).map(MediaSource.remote) ?? .invalidRemote(remote)))
    }
}

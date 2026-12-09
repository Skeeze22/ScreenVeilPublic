import SwiftUI

struct PanelView: View {
    @ObservedObject var session: PanelSession
    @ObservedObject var settings: AppSettings
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        PanelChrome(id: session.id, title: session.type.localizedTitle,
                    cornerRadius: session.settings.cornerRadius, controlsVisible: settings.controlsVisible,
                    onEdit: onEdit, onDelete: onDelete) {
            PanelContent(configuration: session.settings, isVisible: session.isVisible)
        }
    }
}

/// Наведение меняет только отображение
struct PanelChrome<Content: View>: View {
    enum Control: Hashable { case panel, settings, close }
    let id: UUID
    let title: String
    let cornerRadius: CGFloat
    let controlsVisible: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var controlsFrame: CGRect = .zero
    @State private var hovering = false
    @FocusState private var focus: Control?
    @AccessibilityFocusState private var accessibilityFocus: Control?

    private var showsControls: Bool {
        controlsVisible && (hovering || focus != nil || accessibilityFocus != nil)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            content()
            PanelDragArea(cornerRadius: cornerRadius,
                          controlsFrame: controlsFrame, excludesControls: showsControls)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusable(controlsVisible).focusEffectDisabled()
                .focused($focus, equals: .panel)
                .onKeyPress(.return) { guard controlsVisible, focus == .panel else { return .ignored }; onEdit(); return .handled }
            HStack(spacing: 8) {
                Button(action: onDelete) { Image(systemName: "xmark.circle.fill") }
                    .accessibilityLabel(String(localized: "Delete_panel"))
                    .accessibilityIdentifier("panel.close.\(id.uuidString)")
                    .help(String(localized: "Delete_panel"))
                    .focused($focus, equals: .close)
                Button(action: onEdit) { Image(systemName: "gear") }
                    .accessibilityLabel(String(localized: "Panel_settings"))
                    .accessibilityIdentifier("panel.settings.\(id.uuidString)")
                    .help(String(localized: "Panel_settings"))
                    .focused($focus, equals: .settings)
            }
            .buttonStyle(.plain).padding(8).foregroundStyle(.white)
            .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 8)).padding(6)
            .background(GeometryReader { geometry in
                Color.clear.preference(key: PanelControlsFrameKey.self, value: geometry.frame(in: .named(id)))
            })
            .opacity(showsControls ? 1 : 0)
            .allowsHitTesting(showsControls)
            .disabled(!controlsVisible)
            .accessibilityHidden(!controlsVisible)
        }
        .coordinateSpace(name: id)
        .onPreferenceChange(PanelControlsFrameKey.self) { controlsFrame = $0 }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius)).contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onChange(of: controlsVisible) { if !controlsVisible { focus = nil; accessibilityFocus = nil } }
        .accessibilityElement(children: .contain).accessibilityLabel(title)
        .accessibilityIdentifier("panel-\(id.uuidString)")
        .accessibilityRepresentation {
            if controlsVisible {
                VStack {
                    Button(String(localized: "Delete_panel"), action: onDelete)
                        .accessibilityIdentifier("panel.close.\(id.uuidString)")
                        .accessibilityFocused($accessibilityFocus, equals: .close)
                    Button(String(localized: "Panel_settings"), action: onEdit)
                        .accessibilityIdentifier("panel.settings.\(id.uuidString)")
                        .accessibilityFocused($accessibilityFocus, equals: .settings)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
                .accessibilityIdentifier("panel-\(id.uuidString)")
            }
        }
    }
}

private struct PanelControlsFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

/// Единственный рендер для активных панелей и сохранённых предпросмотров
struct PanelContent: View {
    let configuration: PanelSettingsValues
    var isVisible = true

    var body: some View {
        Group {
            if !isVisible { Color.black }
            else {
                switch configuration.content {
                case .black: Color.black
                case .glass:
                    BlurView(material: .hudWindow, blendingMode: .behindWindow)
                        .overlay(RoundedRectangle(cornerRadius: configuration.cornerRadius).stroke(.white.opacity(0.3)))
                case .tint(let color, let opacity): color.opacity(opacity).blur(radius: 1)
                case .color(let color): color
                case .text(let text): TextPanelContent(configuration: text)
                case .image(let path): PanelImageContent(path: path)
                case .gif(let path): PanelGIFContent(path: path)
                case .video(let source): PanelVideoContent(path: source?.serialized ?? "")
                case .web(let url): PanelWebContent(path: url)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TextPanelContent: View {
    let configuration: TextPanelConfiguration
    var body: some View {
        ZStack {
            configuration.background
            Text(configuration.text)
                .font(Font(configuration.renderingFont))
                .foregroundStyle(configuration.foreground).multilineTextAlignment(configuration.alignment)
                .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: configuration.alignment.toAlignment())
        }
    }
}

extension TextAlignment {
    func toAlignment() -> Alignment {
        switch self { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
}

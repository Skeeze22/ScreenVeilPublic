import AppKit
import SwiftUI
import SwiftData

enum AuxiliaryWindowID: Hashable {
    case savePreset, instructions, paywall
    case editor(PanelEditingTarget)

    var nativeIdentifier: String {
        switch self {
        case .savePreset: "window.savePreset"
        case .instructions: "window.instructions"
        case .paywall: "window.paywall"
        case .editor(.active(let id)): "window.editor.active.\(id.uuidString)"
        case .editor(.preset(let id)): "window.editor.preset.\(id.uuidString)"
        }
    }
}

enum AuxiliaryWindowLayout {
    static var level: NSWindow.Level {
        // Выше всех поддерживаемых уровней маски, в том числе после команды показа всех панелей при уже открытом редакторе или окне сохранения
        let highest = PanelWindowLevel.allCases.map { $0.nsWindowLevel.rawValue }.max() ?? NSWindow.Level.screenSaver.rawValue
        return NSWindow.Level(rawValue: highest + 1)
    }

    static func contentRect(size: CGSize, bounds: CGRect, style: NSWindow.StyleMask) -> CGRect {
        let outerSize = NSWindow.frameRect(forContentRect: CGRect(origin: .zero, size: size), styleMask: style).size
        let centered = CGRect(x: bounds.midX - outerSize.width / 2, y: bounds.midY - outerSize.height / 2,
                              width: outerSize.width, height: outerSize.height)
        return NSWindow.contentRect(forFrameRect: PanelGeometry.constrained(centered, to: bounds), styleMask: style)
    }
}

@MainActor
private final class NativeAuxiliaryWindow: NSObject, ManagedWindow, NSWindowDelegate {
    var onClose: (() -> Void)?
    private var controller: NSWindowController?
    private var dismissed: (() -> Void)?

    init<Content: View>(id: AuxiliaryWindowID, title: String, size: CGSize,
                       resizable: Bool = true, dismissed: (() -> Void)? = nil, content: Content) {
        self.dismissed = dismissed
        super.init()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let bounds = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1000, height: 800)
        var style: NSWindow.StyleMask = [.titled, .closable]
        if resizable { style.insert(.resizable) }
        let frame = AuxiliaryWindowLayout.contentRect(size: size, bounds: bounds, style: style)
        let window = NSWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = title
        window.identifier = NSUserInterfaceItemIdentifier(id.nativeIdentifier)
        // Служебные окна должны оставаться доступными над маской с уровнем по умолчанию.
        window.level = AuxiliaryWindowLayout.level
        window.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllApplications, .moveToActiveSpace]
        window.delegate = self
        window.contentView = NSHostingView(rootView: content)
        controller = NSWindowController(window: window)
    }

    func show() {
        controller?.showWindow(nil)
        controller?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func close() { controller?.close() }
    func dispose() {
        controller?.window?.delegate = nil
        controller?.window?.contentView = nil
        controller?.window = nil
        controller = nil
        onClose = nil
        dismissed?(); dismissed = nil
    }
    func windowWillClose(_ notification: Notification) { onClose?() }
}

@MainActor
final class AuxiliaryWindowCoordinator: ObservableObject, AppRouting {
    private let registry = WindowRegistry<AuxiliaryWindowID>()
    @Published private var presetPreviews: [UUID: PanelSettingsValues] = [:]
    private let purchasing: any Purchasing
    private let subscription: any SubscriptionChecking
    private let analytics: any AnalyticsReporting
    var openWindowCount: Int { registry.count }

    init(purchasing: any Purchasing, subscription: any SubscriptionChecking, analytics: any AnalyticsReporting) {
        self.purchasing = purchasing; self.subscription = subscription; self.analytics = analytics
    }

    func showPaywall(reason: PaywallReason, source: String) {
        registry.show(.paywall) {
            let model = PaywallViewModel(reason: reason, source: source, service: purchasing,
                subscription: subscription, analytics: analytics, completed: { [weak self] in self?.registry.close(.paywall) })
            analytics.event("paywall_shown", parameters: ["source": source, "reason": model.paywallReason])
            return NativeAuxiliaryWindow(id: .paywall, title: String(localized: "Buy_pro_subs"), size: CGSize(width: 560, height: 860),
                resizable: false, content: ScrollView { StoreView(viewModel: model) })
        }
    }

    func showInstructions() {
        registry.show(.instructions) {
            NativeAuxiliaryWindow(id: .instructions, title: String(localized: "Instructions_window_title"), size: CGSize(width: 500, height: 800),
                                  content: InstructionsView())
        }
    }

    func showSavePreset(save: @escaping (String) async throws -> Void) {
        registry.show(.savePreset) {
            let model = SavePresetViewModel(persist: save, completed: { [weak self] in self?.registry.close(.savePreset) })
            return NativeAuxiliaryWindow(id: .savePreset, title: String(localized: "Save_preset_window_title"), size: CGSize(width: 400, height: 220),
                content: SavePresetView(model: model, onCancel: { [weak self] in self?.registry.close(.savePreset) }))
        }
    }

    func edit(_ session: PanelSession) {
        let target = PanelEditingTarget.active(session.id)
        showEditor(target: target, values: session.settings, preview: { [weak session] values in
            session?.settings = values
        }) { [weak session] values in
            guard let session else { throw PresetError.panelDeleted }
            session.settings = values
        }
    }

    func previewSettings(for record: PanelData) -> PanelSettingsValues {
        presetPreviews[record.id] ?? PanelSettingsValues(record: record)
    }

    func editPreset(_ record: PanelData, context: ModelContext) {
        let id = record.id
        showEditor(target: .preset(id), values: PanelSettingsValues(record: record),
            preview: { [weak self] values in self?.presetPreviews[id] = values },
            dismissed: { [weak self] in self?.presetPreviews[id] = nil }) { values in
            try PresetRepository.updatePanel(id: id, values: values, environment: EnvironmentValues(), in: context)
        }
    }

    private func showEditor(target: PanelEditingTarget, values: PanelSettingsValues,
                            preview: @escaping (PanelSettingsValues) -> Void,
                            dismissed: (() -> Void)? = nil,
                            apply: @escaping (PanelSettingsValues) throws -> Void) {
        let key = AuxiliaryWindowID.editor(target)
        registry.show(key) {
            let editor = PanelEditSession(initial: values, preview: preview, apply: apply)
            let view = PanelSettingsView(editor: editor, onClose: { [weak self] in self?.registry.close(key) })
            return NativeAuxiliaryWindow(id: key, title: String(localized: "Panel_setting_Window_title"),
                size: CGSize(width: 440, height: 650),
                dismissed: { editor.cancel(); dismissed?() }, content: ScrollView { view })
        }
    }

    func closeEditor(for panelID: UUID) { registry.close(.editor(.active(panelID))) }
    func closePresetEditor(id: UUID) { registry.close(.editor(.preset(id))) }
    func closeAll() { registry.closeAll() }

    func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Error")
        alert.informativeText = message
        // Сообщение об ошибке должно оставаться доступным над маской уровня screenSaver.
        alert.window.level = AuxiliaryWindowLayout.level
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

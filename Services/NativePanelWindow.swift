import AppKit
import SwiftUI


@MainActor
final class NativePanelWindow: NSObject, PanelWindowHandle, NSWindowDelegate {
    private var panel: FloatingPanel<PanelView>?
    private weak var session: PanelSession?
    private let onClose: () -> Void
    private var closing = false

    init(session: PanelSession, settings: AppSettings, onClose: @escaping () -> Void, onEdit: @escaping () -> Void) {
        self.session = session; self.onClose = onClose
        super.init()
        let panel = FloatingPanel(view: { PanelView(session: session, settings: settings, onEdit: onEdit, onDelete: onClose) },
                                  contentRect: session.frame, panelLevel: session.settings.level,
                                  movementLocked: settings.movementLocked)
        panel.identifier = NSUserInterfaceItemIdentifier(session.id.uuidString)
        panel.delegate = self
        self.panel = panel
    }

    func apply(settings: PanelSettingsValues, frame: CGRect, movementLocked: Bool) {
        guard let panel else { return }
        panel.setPanelLevel(settings.level)
        panel.setMovementLocked(movementLocked)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let actualFrame = panel.frame
        if actualFrame != frame {
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, let session = self.session,
                      panel.frame == actualFrame, session.frame == frame else { return }
                session.frame = actualFrame
            }
        }
    }
    func show() { panel?.orderFrontRegardless() }
    func hide() { panel?.orderOut(nil) }
    func close() {
        guard !closing else { return }
        closing = true
        let window = panel
        window?.delegate = nil
        window?.close()
        window?.contentView = nil
        panel = nil
    }
    func windowDidMove(_ notification: Notification) { syncFrame() }
    func windowDidResize(_ notification: Notification) { syncFrame() }
    private func syncFrame() {
        if let panel, let session, session.frame != panel.frame { session.frame = panel.frame }
    }
    func windowWillClose(_ notification: Notification) { onClose() }
}

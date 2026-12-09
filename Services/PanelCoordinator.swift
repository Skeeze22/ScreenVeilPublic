import Foundation
import Combine

@MainActor
protocol PanelWindowHandle: AnyObject {
    func apply(settings: PanelSettingsValues, frame: CGRect, movementLocked: Bool)
    func show()
    func hide()
    func close()
}

/// Этот объект переживает каждое открытие меню
@MainActor
final class PanelCoordinator: ObservableObject {
    typealias Factory = (PanelSession, @escaping () -> Void, @escaping () -> Void) -> any PanelWindowHandle
    @Published private(set) var sessions: [PanelSession] = []
    private var windows: [UUID: any PanelWindowHandle] = [:]
    private var observations: [UUID: AnyCancellable] = [:]
    private var settingsObservation: AnyCancellable?
    private let settings: AppSettings
    private let makeWindow: Factory
    private let edit: (PanelSession) -> Void
    private let closeEditor: (UUID) -> Void
    private let didDelete: (PanelType, Int) -> Void

    init(settings: AppSettings, makeWindow: @escaping Factory,
         edit: @escaping (PanelSession) -> Void, closeEditor: @escaping (UUID) -> Void,
         didDelete: @escaping (PanelType, Int) -> Void = { _, _ in }) {
        self.settings = settings
        self.makeWindow = makeWindow
        self.edit = edit
        self.closeEditor = closeEditor
        self.didDelete = didDelete
        settingsObservation = settings.$movementLocked.sink { [weak self] locked in
            guard let self else { return }
            for session in self.sessions {
                self.windows[session.id]?.apply(settings: session.settings, frame: session.frame, movementLocked: locked)
            }
        }
    }

    @discardableResult
    func add(type: PanelType, frame: CGRect) -> PanelSession {
        add(settings: .defaults(for: type), frame: frame)
    }

    @discardableResult
    func add(settings values: PanelSettingsValues, frame: CGRect) -> PanelSession {
        let session = PanelSession(settings: values, frame: frame)
        let id = session.id
        let handle = makeWindow(session, { [weak self] in self?.close(id: id) }, { [weak self, weak session] in
            guard let session else { return }
            self?.edit(session)
        })
        windows[id] = handle
        sessions.append(session)
        observations[id] = session.$settings.combineLatest(session.$frame).sink { [weak self] values, frame in
            guard let self else { return }
            self.windows[id]?.apply(settings: values, frame: frame, movementLocked: self.settings.movementLocked)
        }
        handle.show()
        return session
    }

    func close(id: UUID, reportDeletion: Bool = true) {
        guard let handle = windows.removeValue(forKey: id) else { return }
        let type = sessions.first(where: { $0.id == id })?.type
        closeEditor(id)
        observations.removeValue(forKey: id)?.cancel()
        sessions.removeAll { $0.id == id }
        handle.close()
        if reportDeletion, let type { didDelete(type, sessions.count) }
    }

    func closeAll() { for id in sessions.map(\.id) { close(id: id, reportDeletion: false) } }

    func showAll() {
        for session in sessions { session.isVisible = true; windows[session.id]?.show() }
    }

    func hideAll() {
        for session in sessions { session.isVisible = false; windows[session.id]?.hide() }
    }

    func restorePresentation(displays: [PanelDisplay]) {
        for session in sessions {
            if let display = PanelGeometry.display(for: session.frame, in: displays) {
                session.frame = PanelGeometry.constrained(session.frame, to: display.visibleFrame)
            }
            windows[session.id]?.apply(settings: session.settings, frame: session.frame, movementLocked: settings.movementLocked)
            if session.isVisible { windows[session.id]?.show() }
        }
    }
}

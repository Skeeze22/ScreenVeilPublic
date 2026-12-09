import Foundation
import Combine

@MainActor
final class MainMenuViewModel: ObservableObject {
    @Published private(set) var presets: [PresetSummary] = []
    @Published private(set) var displays: [PanelDisplay] = []
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?
    let panels: PanelCoordinator
    let settings: AppSettings
    private let repository: any PresetStoring
    private let subscription: any SubscriptionChecking
    private let screens: any DisplayProviding
    private let shortcuts: any ShortcutRegistering
    private let router: any AppRouting
    private let analytics: any AnalyticsReporting
    private let now: () -> Date
    private var started = false
    private var observations: [AnyCancellable] = []
    var isPro: Bool { subscription.hasActiveSubscription }

    init(panels: PanelCoordinator, settings: AppSettings, repository: any PresetStoring,
         subscription: any SubscriptionChecking, screens: any DisplayProviding,
         shortcuts: any ShortcutRegistering, router: any AppRouting, analytics: any AnalyticsReporting,
         now: @escaping () -> Date = Date.init) {
        self.panels = panels; self.settings = settings; self.repository = repository
        self.subscription = subscription; self.screens = screens; self.shortcuts = shortcuts
        self.router = router; self.analytics = analytics; self.now = now
        observations = [panels.objectWillChange.sink { [weak self] in self?.objectWillChange.send() },
                        settings.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }]
        if let observable = subscription as? SubscriptionState {
            observations.append(observable.objectWillChange.sink { [weak self] in self?.objectWillChange.send() })
        }
    }

    func start() {
        guard !started else { return }
        started = true
        shortcuts.start { [weak self] command in self?.handle(command) }
        reloadPresets()
        refreshDisplays()
    }

    func stop() {
        guard started else { return }
        started = false
        shortcuts.stop()
        panels.closeAll()
    }

    func reloadPresets() {
        do { presets = try repository.list() } catch { errorMessage = error.localizedDescription }
    }

    func refreshDisplays() {
        displays = screens.displays
        panels.restorePresentation(displays: displays)
    }

    func handle(_ command: ShortcutCommand, trigger: String = "shortcut") {
        switch command {
        case .show, .hide:
            if command == .show { panels.showAll() } else { panels.hideAll() }
            analytics.event("panels_visibility_changed", parameters: ["action": command == .show ? "show" : "hide", "trigger": trigger, "panels_count": panels.sessions.count])
        case .toggleControls:
            settings.controlsVisible.toggle()
            analytics.event("feature_toggled", parameters: ["feature": "panel_controls_visible", "is_enabled": settings.controlsVisible, "trigger": trigger])
        case .toggleMovementLock:
            settings.movementLocked.toggle()
            analytics.event("feature_toggled", parameters: ["feature": "panel_movement_locked", "is_enabled": settings.movementLocked, "trigger": trigger])
        case .closeAll:
            let count = panels.sessions.count
            panels.closeAll()
            analytics.event("panels_closed", parameters: ["trigger": trigger, "panels_count": count])
        case .panel(let type): Task { await add(type: type, trigger: trigger) }
        case .screen(let index):
            let current = screens.displays
            if current.indices.contains(index) { move(to: current[index].id, trigger: trigger) }
        case .preset(let slot):
            if let number = settings.selectedPreset(slot: slot) { Task { await load(number: number, trigger: trigger) } }
        case .saveFast:
            let name = DateFormatter.localizedString(from: now(), dateStyle: .medium, timeStyle: .medium)
            Task { do { try await save(name: name, trigger: trigger, mode: .fast) } catch { errorMessage = error.localizedDescription } }
        case .saveNamed:
            router.showSavePreset { [weak self] name in try await self?.save(name: name, trigger: trigger) }
        }
    }

    func add(type: PanelType, trigger: String) async {
        do {
            try await authorized { isPro in
                let dynamic = panels.sessions.filter { $0.type.isDynamic }.count + (type.isDynamic ? 1 : 0)
                if let reason = FeatureAccess.panelLimitReason(isPro: isPro, total: panels.sessions.count + 1, dynamic: dynamic) {
                    router.showPaywall(reason: reason, source: "panel_create_\(trigger)"); return
                }
                guard let display = screens.displays.first(where: { $0.frame.contains(screens.pointer) }) ?? screens.displays.first else {
                    throw PresetError.missingDisplay
                }
                let frame = CGRect(x: display.visibleFrame.midX - 150, y: display.visibleFrame.midY - 150, width: 300, height: 300)
                panels.add(type: type, frame: PanelGeometry.constrained(frame, to: display.visibleFrame))
                analytics.event("panel_created", parameters: ["panel_type": String(describing: type).lowercased(), "trigger": trigger, "active_panels_count": panels.sessions.count])
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func load(number: Int, trigger: String) async {
        do {
            try await authorized { isPro in
                let snapshots = try repository.panels(number: number)
                guard !snapshots.isEmpty else { return }
                if let reason = FeatureAccess.panelLimitReason(isPro: isPro, total: snapshots.count, dynamic: snapshots.filter { $0.type.isDynamic }.count) {
                    router.showPaywall(reason: reason, source: "preset_load_\(trigger)"); return
                }
                let frames = try snapshots.map { snapshot -> CGRect in
                    guard let frame = PanelGeometry.restoredFrame(snapshot.localFrame, displayID: snapshot.displayID,
                        legacyIndex: snapshot.legacyScreenIndex, displays: screens.displays) else { throw PresetError.missingDisplay }
                    return frame
                }
                panels.closeAll()
                for (snapshot, frame) in zip(snapshots, frames) { panels.add(settings: snapshot.settings, frame: frame) }
                analytics.event("preset_loaded", parameters: ["panels_count": snapshots.count, "trigger": trigger])
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func save(name: String, trigger: String, mode: SaveMode = .named) async throws {
        try await authorized { isPro in
            guard FeatureAccess.canSavePreset(isPro: isPro, count: try repository.list().count) else {
                router.showPaywall(reason: .savedPresetLimit, source: "preset_save_\(trigger)")
                throw MenuError.presetLimit
            }
            let snapshots = try panels.sessions.map { try PanelSnapshot(session: $0, displays: screens.displays) }
            try repository.save(name: name, panels: snapshots)
            reloadPresets()
            analytics.event("preset_saved", parameters: ["mode": mode.rawValue, "panels_count": snapshots.count, "trigger": trigger])
        }
    }

    func move(to displayID: String, trigger: String = "menu") {
        let current = screens.displays
        guard let target = current.first(where: { $0.id == displayID }) else { return }
        for session in panels.sessions {
            guard let source = PanelGeometry.display(for: session.frame, in: current) else { continue }
            let local = PanelGeometry.localFrame(session.frame, on: source)
            session.frame = PanelGeometry.constrained(local.offsetBy(dx: target.frame.minX, dy: target.frame.minY), to: target.visibleFrame)
        }
        analytics.event("panels_moved_to_screen", parameters: ["screen_index": current.firstIndex(of: target) ?? 0, "trigger": trigger, "panels_count": panels.sessions.count])
    }

    func menuPresented() {
        analytics.event("start_menu_opened", parameters: ["saved_presets_count": presets.count, "active_panels_count": panels.sessions.count])
    }

    func openPaywall(source: String) { router.showPaywall(reason: .manual, source: source) }
    func openInstructions() { router.showInstructions() }

    private func authorized(_ action: (Bool) throws -> Void) async throws {
        guard !isBusy else { throw MenuError.busy }
        isBusy = true
        defer { isBusy = false }
        let pro = try await subscription.refresh()
        try action(pro)
    }
}

enum MenuError: LocalizedError {
    case busy, presetLimit
    var errorDescription: String? {
        switch self {
        case .busy: String(localized: "Operation_in_progress", defaultValue: "Another operation is in progress. Retry when it finishes.")
        case .presetLimit: String(localized: "Buy_pro_reason_1")
        }
    }
}

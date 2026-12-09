import AppKit
import SwiftData
import Combine

/// Точка сборки зависимостей
@MainActor
final class ApplicationRuntime: ObservableObject {
    let persistence: PersistenceController
    let settings: AppSettings
    let subscription: SubscriptionManager
    let windows: AuxiliaryWindowCoordinator
    @Published private(set) var menu: MainMenuViewModel?
    private var observers: [AnyCancellable] = []

    init() {
        let analytics = FirebaseAnalyticsClient()
        let settings = AppSettings()
        let subscription = SubscriptionManager(analytics: analytics)
        let windows = AuxiliaryWindowCoordinator(purchasing: StoreKitService(), subscription: subscription, analytics: analytics)
        self.settings = settings; self.subscription = subscription; self.windows = windows
        #if DEBUG
        // Тестовый запуск получает отдельную временную базу внутри разрешённой
        // области процесса, включая случай запуска с включённым App Sandbox.
        let testStoreURL = ProcessInfo.processInfo.environment["SCREENVEIL_STOREKIT_TESTING"] == "1"
            ? FileManager.default.temporaryDirectory.appendingPathComponent("ScreenVeilTests-\(UUID().uuidString)/default.store")
            : nil
        persistence = PersistenceController(storeURL: testStoreURL)
        #else
        persistence = PersistenceController()
        #endif
        #if DEBUG
        // Тесты захвата сами владеют окнами и политикой активации
        // Запуск обычного меню здесь может включить accessory-режим во время перехода в native fullscreen и зарегистрировать не относящиеся к проверке глобальные горячие клавиши
        let environment = ProcessInfo.processInfo.environment
        if environment["SCREENVEIL_STOREKIT_TESTING"] == "1" { return }
        if environment["SCREENVEIL_CAPTURE_PROBE_OUTPUT"] != nil || environment["SCREENVEIL_PRESENTATION_PROBE_OUTPUT"] != nil { return }
        #endif
        observers.append(persistence.$container.sink { [weak self] container in
            guard let self, let container, self.menu == nil else { return }
            let panels = PanelCoordinator(settings: settings,
                makeWindow: { session, close, edit in NativePanelWindow(session: session, settings: settings, onClose: close, onEdit: edit) },
                edit: { [weak presenter = windows] session in presenter?.edit(session) },
                closeEditor: { [weak presenter = windows] id in presenter?.closeEditor(for: id) },
                didDelete: { type, count in analytics.event("panel_deleted", parameters: ["panel_type": String(describing: type).lowercased(), "active_panels_count": count]) })
            let menu = MainMenuViewModel(panels: panels, settings: settings,
                repository: SwiftDataPresetStore(context: container.mainContext), subscription: subscription,
                screens: SystemDisplays(), shortcuts: KeyboardShortcutRegistry(), router: windows, analytics: analytics)
            self.menu = menu
            self.observers.append(menu.$errorMessage.compactMap { $0 }
                .receive(on: DispatchQueue.main).sink { [weak menu, weak presenter = windows] message in
                    presenter?.showError(message)
                    menu?.errorMessage = nil
                })
            menu.start()
            subscription.start()
        })
        // Применяем настройку синхронно на всё время работы процесса
        observers.append(settings.$showIconInDock.sink { visible in
            NSApp.setActivationPolicy(visible ? .regular : .accessory)
        })
        observers.append(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in self?.menu?.refreshDisplays() })
        observers.append(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                self?.menu?.refreshDisplays(); self?.subscription.checkSubscriptionStatus()
            })
        observers.append(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.subscription.checkSubscriptionStatus() })
        observers.append(NotificationCenter.default.publisher(for: ModelContext.didSave)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in self?.menu?.reloadPresets() })
        observers.append(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in self?.stop() })
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["SCREENVEIL_RUNTIME_PROBE_OUTPUT"] {
            Task { @MainActor [weak self] in
                guard let self else { return }
                await RuntimeProbe.run(runtime: self, output: URL(fileURLWithPath: path, isDirectory: true))
                self.stop()
                NSApp.terminate(nil)
            }
        }
        #endif
    }

    func stop() {
        menu?.stop()
        windows.closeAll()
        subscription.stop()
        observers.removeAll()
    }
}

import Foundation

@MainActor
protocol ManagedWindow: AnyObject {
    var onClose: (() -> Void)? { get set }
    func show()
    func close()
    func dispose()
}

/// Реестр владеет контроллерами и делегатами до закрытия окна, затем освобождает их
@MainActor
final class WindowRegistry<Key: Hashable> {
    private var entries: [Key: any ManagedWindow] = [:]
    var count: Int { entries.count }

    func show(_ key: Key, create: () -> any ManagedWindow) {
        if let existing = entries[key] { existing.show(); return }
        let window = create()
        window.onClose = { [weak self, weak window] in
            self?.entries.removeValue(forKey: key)
            window?.dispose()
        }
        entries[key] = window
        window.show()
    }

    func close(_ key: Key) {
        guard let window = entries.removeValue(forKey: key) else { return }
        window.onClose = nil
        window.close()
        window.dispose()
    }

    func closeAll() { for key in Array(entries.keys) { close(key) } }
}

import Foundation
import Combine

struct SubscriptionSnapshot: Equatable {
    let active: Bool
    let expiration: Date?
}

/// Интерфейс наблюдает за состоянием, а проверка доступа ожидает refresh()
@MainActor
class SubscriptionState: ObservableObject {
    enum State: Equatable {
        case loading
        case active
        case inactive
        case failed(String)
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var expectedDate: Date = .distantPast
    private var refreshTask: Task<SubscriptionSnapshot, Error>?
    private var refreshID: UUID?
    private var expirationTask: Task<Void, Never>?
    private let now: () -> Date
    private let wait: (TimeInterval) async throws -> Void
    private let load: () async throws -> SubscriptionSnapshot
    private let didUpdate: (SubscriptionSnapshot) -> Void

    var hasActiveSubscription: Bool { state == .active && expectedDate > now() }

    init(load: @escaping () async throws -> SubscriptionSnapshot,
         didUpdate: @escaping (SubscriptionSnapshot) -> Void = { _ in },
         now: @escaping () -> Date = Date.init,
         wait: @escaping (TimeInterval) async throws -> Void = { delay in
             try await Task.sleep(nanoseconds: UInt64(min(max(delay, 0), 86400 * 365) * 1_000_000_000))
         }) {
        self.load = load; self.didUpdate = didUpdate; self.now = now; self.wait = wait
    }

    deinit { refreshTask?.cancel(); expirationTask?.cancel() }

    func stop() {
        refreshTask?.cancel(); refreshTask = nil; refreshID = nil
        expirationTask?.cancel(); expirationTask = nil
    }

    func checkSubscriptionStatus() { Task { _ = try? await refresh() } }

    @discardableResult
    func refresh() async throws -> Bool {
        let id: UUID
        let task: Task<SubscriptionSnapshot, Error>
        if let existing = refreshTask, let existingID = refreshID {
            task = existing
            id = existingID
        } else {
            id = UUID()
            let loader = load
            task = Task { let value = try await loader(); try Task.checkCancellation(); return value }
            refreshID = id
            refreshTask = task
        }
        defer {
            if refreshID == id { refreshTask = nil; refreshID = nil }
        }
        do {
            let snapshot = try await task.value
            guard refreshID == nil || refreshID == id else { throw CancellationError() }
            let active = snapshot.active && (snapshot.expiration ?? .distantFuture) > now()
            state = active ? .active : .inactive
            expectedDate = snapshot.expiration ?? (active ? .distantFuture : .distantPast)
            expirationTask?.cancel()
            if active, let expiration = snapshot.expiration {
                let delay = expiration.timeIntervalSince(now())
                let wait = self.wait
                expirationTask = Task { [weak self] in
                    do {
                        try await wait(delay)
                        try Task.checkCancellation()
                        guard let self else { return }
                        if self.expectedDate <= self.now() { self.state = .inactive }
                        _ = try? await self.refresh()
                    } catch { /* При изменении доступа отмена */ }
                }
            }
            didUpdate(SubscriptionSnapshot(active: active, expiration: snapshot.expiration))
            return hasActiveSubscription
        } catch {
            if !(error is CancellationError) { state = .failed(error.localizedDescription) }
            throw error
        }
    }
}

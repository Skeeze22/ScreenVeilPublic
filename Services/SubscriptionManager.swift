import StoreKit

@MainActor
final class SubscriptionManager: SubscriptionState {
    private var updates: Task<Void, Never>?
    init(analytics: any AnalyticsReporting) {
        super.init(load: Self.loadEntitlements, didUpdate: { snapshot in
            analytics.event("subscription_status_changed", parameters: ["has_active_subscription": snapshot.active])
        })
    }

    func start() {
        guard updates == nil else { return }
        checkSubscriptionStatus()
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                // Сильная ссылка удерживается только на время этой итерации,nа не во время ожидания следующей транзакции в общей для процесса последовательности
                if let owner = self { _ = try? await owner.refresh() }
                if case .verified(let transaction) = result { await transaction.finish() }
            }
        }
    }
    override func stop() { updates?.cancel(); updates = nil; super.stop() }
    deinit { updates?.cancel() }

    private static func loadEntitlements() async throws -> SubscriptionSnapshot {
        var verificationError: Error?
        var expiration: Date?
        for await result in Transaction.currentEntitlements {
            try Task.checkCancellation()
            switch result {
            case .verified(let transaction):
                guard StoreProductID.all.contains(transaction.productID), transaction.revocationDate == nil,
                      (transaction.expirationDate ?? .distantFuture) > Date() else { continue }
                expiration = max(expiration ?? .distantPast, transaction.expirationDate ?? .distantFuture)
            case .unverified(_, let error): verificationError = error
            }
        }
        if let expiration { return SubscriptionSnapshot(active: true, expiration: expiration) }
        if let verificationError { throw verificationError }
        return SubscriptionSnapshot(active: false, expiration: nil)
    }
}

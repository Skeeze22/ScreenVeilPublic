import Foundation
import Combine

enum StoreProductID {
    static let monthly = "com.arffis.ScreenCensor.monthly"
    static let annual = "com.arffis.ScreenCensor.annual"
    static let all = [monthly, annual]
}

struct StoreProduct: Identifiable, Equatable {
    let id: String
    let displayName: String
    let price: Decimal
    let displayPrice: String
    let currencyCode: String
}

struct PurchaseReceipt: Equatable {
    let transactionID: String
    let expiration: Date?
}

enum PurchaseOutcome: Equatable {
    case purchased(PurchaseReceipt)
    case pending
    case cancelled
}

@MainActor
protocol Purchasing: AnyObject {
    func products() async throws -> [StoreProduct]
    func purchase(id: String) async throws -> PurchaseOutcome
    func restore() async throws
}

@MainActor
final class PaywallViewModel: ObservableObject {
    enum Operation: Equatable { case idle, loading, purchasing, restoring, failed(String) }
    let reason: PaywallReason
    let source: String
    @Published private(set) var products: [StoreProduct] = []
    @Published private(set) var selectedProductID: String?
    @Published private(set) var operation: Operation = .loading
    @Published private(set) var lastOutcome: PurchaseOutcome?
    private let service: any Purchasing
    private let subscription: any SubscriptionChecking
    private let analytics: any AnalyticsReporting
    private let completed: () -> Void
    private let now: () -> Date
    private var presentedAt: Date?
    private var loadingInProgress = false
    private var didComplete = false
    private var subscriptionObservation: AnyCancellable?

    init(reason: PaywallReason, source: String, service: any Purchasing, subscription: any SubscriptionChecking,
         analytics: any AnalyticsReporting, now: @escaping () -> Date = Date.init, completed: @escaping () -> Void) {
        self.reason = reason; self.source = source; self.service = service
        self.subscription = subscription; self.analytics = analytics; self.completed = completed
        self.now = now
        if let state = subscription as? SubscriptionState {
            subscriptionObservation = state.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self, weak state] in
                if state?.hasActiveSubscription == true { self?.finish() }
            }
        }
    }

    var paywallReason: String { reason.rawValue }
    var selectedProduct: StoreProduct? { products.first { $0.id == selectedProductID } ?? products.first }
    var isLoadingProducts: Bool { operation == .loading }
    var isPurchasing: Bool { operation == .purchasing }
    var isRestoring: Bool { operation == .restoring }
    var actionError: String? { if case .failed(let message) = operation { return message }; return nil }
    var annualSavingsPercent: Int? {
        guard let annual = products.first(where: { $0.id == StoreProductID.annual }),
              let monthly = products.first(where: { $0.id == StoreProductID.monthly }) else { return nil }
        let annualPrice = NSDecimalNumber(decimal: annual.price).doubleValue
        let base = NSDecimalNumber(decimal: monthly.price).doubleValue * 12
        guard annualPrice > 0, base > annualPrice else { return nil }
        return Int(((base - annualPrice) / base * 100).rounded())
    }

    func select(_ id: String) {
        guard !isPurchasing, !isRestoring, products.contains(where: { $0.id == id }) else { return }
        selectedProductID = id
        operation = .idle
        analytics.event("paywall_plan_selected", parameters: parameters(product: selectedProduct))
    }

    func load() async {
        guard !loadingInProgress, products.isEmpty else { return }
        loadingInProgress = true
        defer { loadingInProgress = false }
        operation = .loading
        do {
            if try await subscription.refresh() { operation = .idle; finish(); return }
            products = try await service.products().sorted { order($0) < order($1) }
            selectedProductID = products.first?.id
            operation = .idle
            analytics.event(products.isEmpty ? "paywall_products_unavailable" : "paywall_products_loaded",
                            parameters: ["source": source, "reason": paywallReason, "products_count": products.count])
        } catch { operation = .failed(error.localizedDescription) }
    }

    func purchase() async {
        guard operation != .purchasing, operation != .restoring, operation != .loading,
              let selectedProduct else { return }
        operation = .purchasing
        analytics.event("purchase_attempted", parameters: parameters(product: selectedProduct))
        do {
            let result = try await service.purchase(id: selectedProduct.id)
            lastOutcome = result
            operation = .idle
            switch result {
            case .purchased:
                let fields = parameters(product: selectedProduct)
                analytics.event("purchase_completed", parameters: fields)
                analytics.event("purchase_revenue", parameters: fields)
                // Верифицированная покупка успешна, даже если последующее обновлениет статуса временно недоступно. Повторять списание нельзя
                _ = try? await subscription.refresh()
                finish()
            case .pending: analytics.event("purchase_pending", parameters: parameters(product: selectedProduct))
            case .cancelled: analytics.event("purchase_cancelled", parameters: parameters(product: selectedProduct))
            }
        } catch {
            operation = .failed(error.localizedDescription)
            analytics.event("purchase_failed", parameters: parameters(product: selectedProduct))
        }
    }

    func restore() async {
        guard !isPurchasing, !isRestoring, !isLoadingProducts else { return }
        operation = .restoring
        analytics.event("restore_attempted", parameters: parameters(product: nil))
        do {
            try await service.restore()
            let active = try await subscription.refresh()
            operation = .idle
            analytics.event("restore_completed", parameters: ["source": source, "reason": paywallReason, "has_active_subscription": active])
            if active { finish() }
        } catch {
            operation = .failed(error.localizedDescription)
            analytics.event("restore_failed", parameters: parameters(product: nil))
        }
    }

    private func order(_ product: StoreProduct) -> Int {
        product.id == StoreProductID.annual ? 0 : (product.id == StoreProductID.monthly ? 1 : 2)
    }

    private func finish() {
        guard !didComplete else { return }
        didComplete = true
        completed()
    }

    func appeared() { if presentedAt == nil { presentedAt = now() } }
    func disappeared() {
        guard let start = presentedAt else { return }
        presentedAt = nil
        analytics.event("paywall_time_spent", parameters: ["source": source, "reason": paywallReason,
                         "duration_seconds": max(0, Int(now().timeIntervalSince(start)))])
    }

    private func parameters(product: StoreProduct?) -> [String: Any] {
        var result: [String: Any] = ["source": source, "reason": paywallReason]
        if let product {
            result["product_id"] = product.id
            result["price"] = NSDecimalNumber(decimal: product.price).doubleValue
            result["value"] = NSDecimalNumber(decimal: product.price).doubleValue
            result["currency"] = product.currencyCode
            result["plan"] = product.id == StoreProductID.annual ? "annual" : "monthly"
        }
        return result
    }
}

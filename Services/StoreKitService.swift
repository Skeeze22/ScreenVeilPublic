import StoreKit

/// Только операции SDK
@MainActor
final class StoreKitService: Purchasing {
    private var loaded: [String: Product] = [:]

    func products() async throws -> [StoreProduct] {
        let products = try await Product.products(for: StoreProductID.all)
        loaded = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
        return products.map {
            StoreProduct(
                id: $0.id, displayName: $0.displayName, price: $0.price,
                displayPrice: $0.displayPrice, currencyCode: $0.priceFormatStyle.currencyCode.uppercased())
        }
    }

    func purchase(id: String) async throws -> PurchaseOutcome {
        guard let product = loaded[id] else { throw StoreError.productUnavailable }
        let result: Product.PurchaseResult
        do { result = try await product.purchase() } catch StoreKitError.userCancelled { return .cancelled }
        switch result {
        case .success(let result):
            switch result {
            case .verified(let transaction):
                await transaction.finish()
                return .purchased(
                    PurchaseReceipt(transactionID: String(transaction.id), expiration: transaction.expirationDate))
            case .unverified(_, let error): throw error
            }
        case .pending: return .pending
        case .userCancelled: return .cancelled
        @unknown default: throw StoreError.unknownResult
        }
    }

    func restore() async throws { try await AppStore.sync() }

    enum StoreError: LocalizedError {
        case productUnavailable, unknownResult
        var errorDescription: String? { String(localized: "Something goes wrong...") }
    }
}

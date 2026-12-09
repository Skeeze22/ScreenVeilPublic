import Combine
import Foundation

/// Новый запрос или исчезновение представления инвалидирует старые результаты, даже если сервис игнорирует кооперативную отмену
@MainActor final class PanelMediaLoadState<Value>: ObservableObject {
    @Published private(set) var value: Value?
    @Published private(set) var error: String?
    private var requestID: UUID?

    func clear() {
        requestID = nil
        value = nil
        error = nil
    }

    func load(_ operation: () async throws -> Value) async {
        let id = UUID()
        requestID = id
        value = nil
        error = nil
        do {
            let result = try await operation()
            guard requestID == id, !Task.isCancelled else { return }
            value = result
        } catch {
            guard requestID == id, !Task.isCancelled, !(error is CancellationError) else { return }
            self.error = error.localizedDescription
        }
    }
}

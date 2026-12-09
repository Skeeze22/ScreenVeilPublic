import Foundation
import Combine

@MainActor
final class SavePresetViewModel: ObservableObject {
    @Published var name = ""
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    private let persist: (String) async throws -> Void
    private let completed: () -> Void

    init(persist: @escaping (String) async throws -> Void, completed: @escaping () -> Void) {
        self.persist = persist; self.completed = completed
    }

    func save() async {
        guard !isSaving else { return }
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { errorMessage = PresetError.invalidPreset.localizedDescription; return }
        isSaving = true
        defer { isSaving = false }
        do { try await persist(value); completed() }
        catch { errorMessage = error.localizedDescription }
    }
}

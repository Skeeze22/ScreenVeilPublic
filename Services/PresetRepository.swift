import Foundation
import SwiftData
import SwiftUI

/// Метаданные и панели фиксируются одним сохранением SwiftData
/// Старые имена из UserDefaults читаются только при однократном импорте
@Model
final class PresetData {
    var number: Int
    var name: String

    init(number: Int, name: String) {
        self.number = number
        self.name = name
    }
}

@MainActor
enum PresetRepository {
    static func count(in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<PresetData>())
    }

    static func nextNumber(in context: ModelContext) throws -> Int {
        let numbers = try context.fetch(FetchDescriptor<PresetData>()).map(\.number)
        let current = max(numbers.max() ?? 0, 0)
        guard current < Int.max else { throw PresetError.numberExhausted }
        let next = current + 1
        // В прежних настройках клавиш число 1000 означает отсутствие назначенного пресета.
        return next == PresetAssignmentStorage.legacyUnassignedNumber ? 1001 : next
    }

    static func updatePanel(id: UUID, values: PanelSettingsValues,
                            environment: EnvironmentValues, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<PanelData>(predicate: #Predicate { $0.id == id })
        guard let panel = try context.fetch(descriptor).first else {
            throw PresetError.panelDeleted
        }
        guard panel.panelType == values.content.type else { throw PresetError.invalidPreset }
        try values.validate()
        values.apply(to: panel, environment: environment)
        do { try context.save() } catch { context.rollback(); throw error }
    }
    static func name(for number: Int, in context: ModelContext) -> String {
        let descriptor = FetchDescriptor<PresetData>(predicate: #Predicate { $0.number == number })
        return (try? context.fetch(descriptor).first?.name) ?? String(localized: "Name_error")
    }

    static func importLegacyNames(in context: ModelContext, defaults: UserDefaults = .standard) throws {
        let records = try context.fetch(FetchDescriptor<PanelData>())
        let existing = Set(try context.fetch(FetchDescriptor<PresetData>()).map(\.number))
        for number in Set(records.compactMap(\.presetId)).subtracting(existing) {
            context.insert(PresetData(number: number,
                                      name: defaults.string(forKey: "preset\(number)") ?? "Preset \(number)"))
        }
        try context.save()
    }

    static func save(name: String, panels: [PanelData], in context: ModelContext) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !panels.isEmpty, let number = panels.first?.presetId,
              panels.allSatisfy({ $0.presetId == number }) else {
            throw PresetError.invalidPreset
        }
        guard try context.fetchCount(FetchDescriptor<PresetData>(predicate: #Predicate { $0.number == number })) == 0 else {
            throw PresetError.duplicateNumber
        }
        do {
            context.insert(PresetData(number: number, name: trimmed))
            for panel in panels { context.insert(panel) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func delete(number: Int, in context: ModelContext, defaults: UserDefaults = .standard) throws {
        do {
            for panel in try context.fetch(FetchDescriptor<PanelData>(predicate: #Predicate { $0.presetId == number })) {
                context.delete(panel)
            }
            for preset in try context.fetch(FetchDescriptor<PresetData>(predicate: #Predicate { $0.number == number })) {
                context.delete(preset)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        clearLegacyReferences(number: number, defaults: defaults)
    }

    static func delete(panel: PanelData, in context: ModelContext, defaults: UserDefaults = .standard) throws {
        guard let number = panel.presetId else {
            context.delete(panel)
            do { try context.save() } catch { context.rollback(); throw error }
            return
        }
        let siblings = try context.fetch(FetchDescriptor<PanelData>(predicate: #Predicate { $0.presetId == number }))
        if siblings.count == 1 {
            try delete(number: number, in: context, defaults: defaults)
        } else {
            context.delete(panel)
            do { try context.save() } catch { context.rollback(); throw error }
        }
    }

    private static func clearLegacyReferences(number: Int, defaults: UserDefaults) {
        defaults.removeObject(forKey: "preset\(number)")
        for slot in PresetShortcutSlot.allCases where PresetAssignmentStorage.number(for: slot, defaults: defaults) == number {
            PresetAssignmentStorage.set(nil, for: slot, defaults: defaults)
        }
    }
}

enum PresetError: LocalizedError {
    case invalidPreset
    case missingDisplay
    case duplicateNumber
    case panelDeleted
    case numberExhausted

    var errorDescription: String? {
        switch self {
        case .invalidPreset: String(localized: "Preset_invalid", defaultValue: "Enter a preset name and add at least one panel.")
        case .missingDisplay: String(localized: "Display_unavailable", defaultValue: "No display is available. The preset was not saved.")
        case .panelDeleted: String(localized: "Panel_deleted", defaultValue: "This panel was deleted. Close its editor.")
        case .duplicateNumber: String(localized: "Preset_conflict", defaultValue: "This preset already exists. Retry saving with a new preset number.")
        case .numberExhausted: String(localized: "Preset_numbers_exhausted", defaultValue: "A new preset number could not be allocated. Contact support.")
        }
    }
}

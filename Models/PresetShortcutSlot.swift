import Foundation

enum PresetShortcutSlot: Int, CaseIterable, Identifiable {
    case first = 1, second, third
    var id: Int { rawValue }
    var preferenceKey: String { "selectedPreset\(rawValue)" }
    var assignmentKey: String { "presetShortcut.\(rawValue)" }
}

enum PresetAssignmentStorage {
    static let legacyUnassignedNumber = 1000
    static func number(for slot: PresetShortcutSlot, defaults: UserDefaults) -> Int? {
        if let number = defaults.object(forKey: slot.assignmentKey) as? Int { return number }
        guard let number = defaults.object(forKey: slot.preferenceKey) as? Int,
              number != legacyUnassignedNumber else { return nil }
        return number
    }
    static func set(_ number: Int?, for slot: PresetShortcutSlot, defaults: UserDefaults) {
        if let number { defaults.set(number, forKey: slot.assignmentKey) }
        else { defaults.removeObject(forKey: slot.assignmentKey) }
        defaults.removeObject(forKey: slot.preferenceKey)
    }
}

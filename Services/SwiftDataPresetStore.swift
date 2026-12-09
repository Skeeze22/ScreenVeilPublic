import Foundation
import SwiftData

@MainActor
final class SwiftDataPresetStore: PresetStoring {
    let context: ModelContext

    init(context: ModelContext) { self.context = context }

    func list() throws -> [PresetSummary] {
        try context.fetch(FetchDescriptor<PresetData>(sortBy: [SortDescriptor(\.number)]))
            .map { PresetSummary(number: $0.number, name: $0.name) }
    }

    func panels(number: Int) throws -> [PanelSnapshot] {
        try context.fetch(FetchDescriptor<PanelData>(predicate: #Predicate { $0.presetId == number },
                                                    sortBy: [SortDescriptor(\.positionQueue)]))
            .map(PanelSnapshot.init(record:))
    }

    func save(name: String, panels: [PanelSnapshot]) throws {
        let number = try PresetRepository.nextNumber(in: context)
        let records = panels.enumerated().map { $0.element.record(number: number, position: $0.offset) }
        try PresetRepository.save(name: name, panels: records, in: context)
    }
}

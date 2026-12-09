import SwiftUI
import Combine

/// Координатор приложения владеет одним экземпляром для каждой активной панели
/// Представления наблюдают за ним, а нативное окно синхронизируется через мост
@MainActor
final class PanelSession: ObservableObject, Identifiable {
    let id: UUID
    var type: PanelType { settings.content.type }
    @Published var settings: PanelSettingsValues
    @Published var frame: CGRect
    @Published var isVisible = true

    init(id: UUID = UUID(), settings: PanelSettingsValues, frame: CGRect) {
        self.id = id; self.settings = settings; self.frame = frame
    }

    convenience init(type: PanelType, frame: CGRect) {
        self.init(settings: .defaults(for: type), frame: frame)
    }

}


struct PanelSnapshot {
    var type: PanelType { settings.content.type }
    let settings: PanelSettingsValues
    let localFrame: CGRect
    let displayID: String?
    let legacyScreenIndex: Int

    @MainActor
    init(session: PanelSession, displays: [PanelDisplay]) throws {
        guard let display = PanelGeometry.display(for: session.frame, in: displays),
              let index = displays.firstIndex(of: display) else { throw PresetError.missingDisplay }
        settings = session.settings
        localFrame = PanelGeometry.localFrame(session.frame, on: display)
        displayID = display.id
        legacyScreenIndex = index
    }

    init(record: PanelData) {
        settings = PanelSettingsValues(record: record)
        localFrame = record.savedFrame
        displayID = record.displayID
        legacyScreenIndex = record.Screen
    }

    func record(number: Int, position: Int) -> PanelData {
        let result = PanelData(presetId: number, positionQueue: position, panelType: type,
            x: Int(localFrame.minX), y: Int(localFrame.minY), width: Int(localFrame.width), height: Int(localFrame.height),
            color: ColorModel(red: 0, green: 0, blue: 0, alpha: 1), text: "", path: "",
            Screen: legacyScreenIndex, cornerRadius: settings.cornerRadius, opacity: 1,
            textColor: ColorModel(red: 1, green: 1, blue: 1, alpha: 1), textFont: "Helvetica",
            textAlignment: .leading, textSize: 15, windowLevel: settings.level)
        settings.apply(to: result, environment: EnvironmentValues())
        result.displayID = displayID
        result.savedFrame = localFrame
        return result
    }
}

@MainActor
final class PanelEditSession: ObservableObject {
    let initial: PanelSettingsValues
    @Published var draft: PanelSettingsValues {
        didSet {
            guard draft != oldValue, !didCommit, !cancelled,
                  let preview, (try? draft.validate()) != nil else { return }
            preview(draft)
            hasPreviewed = true
        }
    }
    private(set) var didCommit = false
    private(set) var cancelled = false
    private var hasPreviewed = false
    private let preview: ((PanelSettingsValues) -> Void)?
    private let apply: (PanelSettingsValues) throws -> Void

    init(initial: PanelSettingsValues, preview: ((PanelSettingsValues) -> Void)? = nil,
         apply: @escaping (PanelSettingsValues) throws -> Void) {
        self.initial = initial
        draft = initial
        self.preview = preview
        self.apply = apply
    }

    func commit(_ value: PanelSettingsValues) throws {
        guard !didCommit, !cancelled else { return }
        try value.validate()
        try apply(value)
        didCommit = true
    }

    func cancel() {
        guard !didCommit, !cancelled else { return }
        cancelled = true
        if hasPreviewed { preview?(initial) }
    }
}

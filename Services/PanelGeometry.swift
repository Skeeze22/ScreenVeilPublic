import AppKit

/// Геометрия сохраняется в пунктах относительно полного frame дисплея, а не икселях или относительно visibleFrame
struct PanelDisplay: Identifiable, Equatable {
    let id: String
    let name: String
    let frame: CGRect
    let visibleFrame: CGRect

    static var current: [PanelDisplay] {
        NSScreen.screens.map { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let identifier = number.flatMap { CGDisplayCreateUUIDFromDisplayID($0.uint32Value)?.takeRetainedValue() }
                .map { CFUUIDCreateString(nil, $0) as String } ?? screen.localizedName
            return PanelDisplay(id: identifier, name: screen.localizedName,
                                frame: screen.frame, visibleFrame: screen.visibleFrame)
        }
    }
}


/// Сохраняем относительно полного frame, при восстановлении ограничиваем visibleFrame
/// Если UUID отсутствует, выбираем допустимый старый индекс, затем первый доступный экран
/// При отсутствии экранов возвращаем nil
enum PanelGeometry {
    static func display(for frame: CGRect, in displays: [PanelDisplay]) -> PanelDisplay? {
        // Для окна на стыке экранов выбираем дисплей с наибольшей площадью пересечения.
        let overlaps = displays.map { ($0, frame.intersection($0.frame)) }
        if let best = overlaps.filter({ !$0.1.isNull && !$0.1.isEmpty })
            .max(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) {
            return best.0
        }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return displays.min {
            hypot($0.frame.midX - center.x, $0.frame.midY - center.y) <
            hypot($1.frame.midX - center.x, $1.frame.midY - center.y)
        }
    }

    static func localFrame(_ frame: CGRect, on display: PanelDisplay) -> CGRect {
        frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
    }

    static func restoredFrame(_ local: CGRect, displayID: String?, legacyIndex: Int,
                              displays: [PanelDisplay]) -> CGRect? {
        guard let target = displays.first(where: { $0.id == displayID }) ??
                (displays.indices.contains(legacyIndex) ? displays[legacyIndex] : displays.first) else { return nil }
        return constrained(local.offsetBy(dx: target.frame.minX, dy: target.frame.minY),
                           to: target.visibleFrame)
    }

    static func constrained(_ frame: CGRect, to bounds: CGRect) -> CGRect {
        let width = min(max(frame.width.isFinite ? frame.width : 300, 1), bounds.width)
        let height = min(max(frame.height.isFinite ? frame.height : 300, 1), bounds.height)
        let x = frame.minX.isFinite ? frame.minX : bounds.minX
        let y = frame.minY.isFinite ? frame.minY : bounds.minY
        return CGRect(x: min(max(x, bounds.minX), bounds.maxX - width),
                      y: min(max(y, bounds.minY), bounds.maxY - height), width: width, height: height)
    }
}

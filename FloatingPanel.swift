//
//  FloatingPanel.swift
//  Screen censor
//
//  Created by Егор Грива on 15.01.2025.
//

import Foundation
import SwiftUI
import AppKit


class FloatingPanel<Content: View>: NSPanel {
    init(
        @ViewBuilder view: () -> Content,
        contentRect: NSRect,
        panelLevel: PanelWindowLevel = .screenSaver,
        movementLocked: Bool = false) {
            super.init(
                contentRect: contentRect,
                styleMask: [.borderless, .resizable, .nonactivatingPanel],
                backing: .buffered,
                defer: true)
            isFloatingPanel = true
            level = panelLevel.nsWindowLevel
                            
            collectionBehavior = [.fullScreenAuxiliary, .canJoinAllApplications, .canJoinAllSpaces]
            animationBehavior = .utilityWindow
            setMovementLocked(movementLocked)

            // Маска должна быть доступна для захвата дисплея
            sharingType = .readOnly
            isReleasedWhenClosed = false
            hidesOnDeactivate = false
            let hosting = NSHostingView(rootView: view())
            // Обводка корневого hosting view не должна оставаться на прежнем месте при нативном перемещении неактивирующего окна
            hosting.focusRingType = .none
            contentView = hosting
            backgroundColor = .clear
    }

    func setPanelLevel(_ panelLevel: PanelWindowLevel) {
        let requested = panelLevel.nsWindowLevel
        if level != requested { level = requested }
    }

    func setMovementLocked(_ isLocked: Bool) {
        let movable = !isLocked
        if isMovable != movable { isMovable = movable }
        if isMovableByWindowBackground != movable { isMovableByWindowBackground = movable }
        var requestedStyle = styleMask
        if movable { requestedStyle.insert(.resizable) }
        else { requestedStyle.remove(.resizable) }
        // При движении модель обновляется на каждом шаге
        if styleMask != requestedStyle { styleMask = requestedStyle }
    }

    override var canBecomeKey: Bool {
        return true
    }
     
    override var canBecomeMain: Bool {
        return true
    }
}

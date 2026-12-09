//
//  PanelModels.swift
//  Screen censor
//
//  Created by Егор Грива on 30.01.2025.
//

import Foundation
import SwiftData
import SwiftUI
import AppKit


@Model
class PanelData {
    var id: UUID = UUID()
    var presetId: Int? //номер пресета
    var positionQueue: Int // Порядок отображения внутри пресета
    var panelType: PanelType //тип панели
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var color: ColorModel //для текстового, цветного и блюр блока
    var text: String //для текстового блока
    var path: String //универсальный, для ссылок, видео, картинок и гифок
    var Screen: Int //нужный экран
    var cornerRadius: CGFloat
    var opacity: Double //для блюр блока
    var textColor: ColorModel //для текстового цвета
    var textFont: String
    var textAlignment: TextAlignmentType
    var textSize: Int
    var windowLevelRawValue: String?
    var displayID: String?
    var frameData: Data?

    /// Необязательные данные точной геометрии сохраняют дробные координаты без изменения целочисленных полей существующих хранилищ
    var savedFrame: CGRect {
        get {
            if let frameData, let value = try? JSONDecoder().decode(CGRect.self, from: frameData) { return value }
            return CGRect(x: x, y: y, width: width, height: height)
        }
        set { frameData = try? JSONEncoder().encode(newValue) }
    }
    
    var windowLevel: PanelWindowLevel {
        get { PanelWindowLevel(rawValue: windowLevelRawValue ?? "") ?? .screenSaver }
        set { windowLevelRawValue = newValue.rawValue }
    }
    
    init(presetId: Int, positionQueue: Int, panelType: PanelType, x: Int, y: Int, width: Int, height: Int, color: ColorModel, text: String, path: String, Screen: Int, cornerRadius: CGFloat, opacity: Double, textColor: ColorModel, textFont: String, textAlignment: TextAlignmentType, textSize: Int, windowLevel: PanelWindowLevel = .screenSaver) {
        self.presetId = presetId
        self.positionQueue = positionQueue
        self.panelType = panelType
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.color = color
        self.text = text
        self.path = path
        self.Screen = Screen
        self.cornerRadius = cornerRadius
        self.opacity = opacity
        self.textColor = textColor
        self.textFont = textFont
        self.textAlignment = textAlignment
        self.textSize = textSize
        self.windowLevelRawValue = windowLevel.rawValue
    }
}

enum PanelWindowLevel: String, Codable, CaseIterable {
    case normal
    case floating
    case modalPanel
    case mainMenu
    case statusBar
    case screenSaver
}

extension PanelWindowLevel {
    var localizedTitle: String {
        switch self {
            case .normal:
                String(localized: "Panel_level_normal", comment: "Обычный уровень панели")
            case .floating:
                String(localized: "Panel_level_floating", comment: "Панель поверх окон")
            case .modalPanel:
                String(localized: "Panel_level_modal_panel", comment: "Уровень диалогового окна")
            case .mainMenu:
                String(localized: "Panel_level_main_menu", comment: "Уровень главного меню")
            case .statusBar:
                String(localized: "Panel_level_status_bar", comment: "Уровень строки меню")
            case .screenSaver:
                String(localized: "Panel_level_screen_saver", comment: "Панель поверх всего")
        }
    }
    
    var nsWindowLevel: NSWindow.Level {
        switch self {
            case .normal:
                .normal
            case .floating:
                .floating
            case .modalPanel:
                .modalPanel
            case .mainMenu:
                .mainMenu
            case .statusBar:
                .statusBar
            case .screenSaver:
                .screenSaver
        }
    }
}

enum PanelType: Codable, Hashable, CaseIterable {
    case Black
    case Glass
    case Blur
    case Color
    case Text
    case Image
    case Video
    case Web
    case GIF
}

extension PanelType {
    var localizedTitle: String {
        switch self {
            case .Black:
                String(localized: "Black_panel", comment: "Черная панель")
            case .Glass:
                String(localized: "Glass_panel", comment: "Стеклянная панель")
            case .Blur:
                String(localized: "Blur_panel", comment: "Затемненная панель")
            case .Color:
                String(localized: "Color_panel", comment: "Цветная панель")
            case .Text:
                String(localized: "Text_panel", comment: "Панель с текстом")
            case .Image:
                String(localized: "Image_panel", comment: "Панель с картинкой")
            case .Video:
                String(localized: "Video_panel", comment: "Панель с видео")
            case .Web:
                String(localized: "Web_panel", comment: "Панель с веб-страницей")
            case .GIF:
                String(localized: "GIF_panel", comment: "Панель с GIF")
        }
    }

    var isDynamic: Bool {
        switch self {
            case .Text, .Image, .Video, .Web, .GIF:
                true
            case .Black, .Glass, .Blur, .Color:
                false
        }
    }
}

enum TextAlignmentType:  Codable {
    case leading
    case trailing
    case center
}


extension TextAlignment {
    var toAlignmentType: TextAlignmentType {
        switch self {
            case .leading: return .leading
            case .trailing: return .trailing
            case .center: return .center
        }
    }
}

// Конвертация из TextAlignmentType в SwiftUI.TextAlignment
extension TextAlignmentType {
    var toTextAlignment: TextAlignment {
        switch self {
            case .leading: return .leading
            case .trailing: return .trailing
            case .center: return .center
        }
    }
}




struct ColorModel : Codable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat
    
    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

extension ColorModel {
    /// Старые хранилища могут содержать компоненты цвета в диапазоне 0...255, новые записи сохраняют цвета SwiftUI в диапазоне 0...1.
    var normalized: ColorModel {
        ColorModel(
            red: ColorModel.normalizeComponent(red),
            green: ColorModel.normalizeComponent(green),
            blue: ColorModel.normalizeComponent(blue),
            alpha: ColorModel.normalizeComponent(alpha)
        )
    }

    private static func normalizeComponent(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 0 }
        return min(max(value > 1 ? value / 255 : value, 0), 1)
    }
}

extension PanelData {
    var resolvedColor: ColorModel {
        color.normalized
    }

    var resolvedTextColor: ColorModel {
        textColor.normalized
    }

    var resolvedTextFontName: String {
        if textFont.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return panelType == .Text ? "SFPro-Regular" : "HelveticaNeue-Light"
        }

        return textFont
    }

    var resolvedTextSize: Int {
        if panelType == .Text && textSize <= 0 {
            return 15
        }

        return textSize
    }
}


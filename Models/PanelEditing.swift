import SwiftUI
import AppKit

/// UUID активной и сохранённой панелей задают разные цели редактора
enum PanelEditingTarget: Hashable {
    case active(UUID)
    case preset(UUID)
}

struct TextPanelConfiguration: Equatable {
    var background: Color = .black
    var text = ""
    var foreground: Color = .white
    var fontName = "Helvetica"
    var alignment: TextAlignment = .leading
    var size = 15

    /// При отсутствии шрифта на этом Mac рендер использует системный, сохраняя сходное имя семейства
    var renderingFont: NSFont {
        NSFont(name: fontName, size: CGFloat(max(size, 1))) ?? .systemFont(ofSize: CGFloat(max(size, 1)))
    }
}

/// Параметры принадлежат только выбранному типу содержимого.
enum PanelContentConfiguration: Equatable {
    case black, glass
    case tint(color: Color, opacity: Double)
    case color(Color)
    case text(TextPanelConfiguration)
    case image(path: String)
    case video(MediaSource?)
    case web(url: String)
    case gif(path: String)

    var type: PanelType {
        switch self {
        case .black: .Black
        case .glass: .Glass
        case .tint: .Blur
        case .color: .Color
        case .text: .Text
        case .image: .Image
        case .video: .Video
        case .web: .Web
        case .gif: .GIF
        }
    }
}

struct PanelSettingsValues: Equatable {
    var level: PanelWindowLevel = .screenSaver
    var cornerRadius: CGFloat = 20
    var content: PanelContentConfiguration

    static func defaults(for type: PanelType) -> Self {
        let tint = Color(red: 51.0 / 255, green: 153.0 / 255, blue: 1)
        let content: PanelContentConfiguration
        switch type {
        case .Black: content = .black
        case .Glass: content = .glass
        case .Blur: content = .tint(color: tint, opacity: 0.8)
        case .Color: content = .color(tint)
        case .Text: content = .text(TextPanelConfiguration())
        case .Image: content = .image(path: "")
        case .Video: content = .video(nil)
        case .Web: content = .web(url: "")
        case .GIF: content = .gif(path: "")
        }
        return Self(content: content)
    }

    // Доступ к текстовому черновику
    var text: String {
        get { if case .text(let value) = content { return value.text }; return "" }
        set { if case .text(var value) = content { value.text = newValue; content = .text(value) } }
    }

    init(level: PanelWindowLevel = .screenSaver, cornerRadius: CGFloat = 20, content: PanelContentConfiguration) {
        self.level = level; self.cornerRadius = cornerRadius; self.content = content
    }

    init(record: PanelData) {
        self = .defaults(for: record.panelType)
        level = record.windowLevel; cornerRadius = record.cornerRadius
        let color = record.resolvedColor.swiftUIColor
        switch record.panelType {
        case .Black, .Glass: break
        case .Blur: content = .tint(color: color, opacity: record.opacity)
        case .Color: content = .color(color)
        case .Text:
            content = .text(TextPanelConfiguration(background: color, text: record.text,
                foreground: record.resolvedTextColor.swiftUIColor, fontName: record.resolvedTextFontName,
                alignment: record.textAlignment.toTextAlignment, size: max(record.resolvedTextSize, 1)))
        case .Image: content = .image(path: record.path)
        case .GIF: content = .gif(path: record.path)
        case .Video: content = .video(MediaSource(serialized: record.path))
        case .Web: content = .web(url: record.path)
        }
    }

    func validate() throws {
        switch content {
        case .web(let value) where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && MediaSource.remoteURL(value) == nil:
            throw PanelConfigurationError.invalidRemoteURL
        case .video(.invalidRemote): throw PanelConfigurationError.invalidRemoteURL
        case .video(.remote(let url)) where MediaSource.remoteURL(url.absoluteString) == nil:
            throw PanelConfigurationError.invalidRemoteURL
        default: break
        }
    }

    /// Единственный адаптер из состояния панели в запись хранилища
    /// При редактировании неактивные старые поля сохраняются, чтобы не потерять данные прежних типов
    func apply(to panel: PanelData, environment: EnvironmentValues) {
        panel.windowLevel = level; panel.cornerRadius = cornerRadius
        switch content {
        case .black, .glass: break
        case .tint(let color, let opacity): panel.color = color.model(in: environment); panel.opacity = opacity
        case .color(let color): panel.color = color.model(in: environment)
        case .text(let value):
            panel.color = value.background.model(in: environment); panel.text = value.text
            panel.textColor = value.foreground.model(in: environment); panel.textFont = value.fontName
            panel.textAlignment = value.alignment.toAlignmentType; panel.textSize = value.size
        case .image(let path), .gif(let path): panel.path = path
        case .video(let source): panel.path = source?.serialized ?? ""
        case .web(let url): panel.path = url
        }
    }
}

extension ColorModel {
    var swiftUIColor: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }
}

extension Color {
    func model(in environment: EnvironmentValues) -> ColorModel {
        let value = resolve(in: environment)
        return ColorModel(red: CGFloat(value.red), green: CGFloat(value.green),
                          blue: CGFloat(value.blue), alpha: CGFloat(value.opacity))
    }
}

enum PanelConfigurationError: LocalizedError {
    case invalidRemoteURL
    var errorDescription: String? { String(localized: "Invalid_web_URL", defaultValue: "Enter a valid HTTP or HTTPS URL.") }
}

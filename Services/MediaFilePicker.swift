import AppKit
import UniformTypeIdentifiers

@MainActor
enum MediaFilePicker {
    enum Kind { case image, gif, video }

    static func select(_ kind: Kind) async throws -> String? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.level = .screenSaver
        switch kind {
        case .image: panel.allowedContentTypes = [.image]
        case .gif: panel.allowedContentTypes = [.gif]
        case .video: panel.allowedContentTypes = [.movie, .video, .audiovisualContent]
        }
        let response = await withCheckedContinuation { continuation in panel.begin { continuation.resume(returning: $0) } }
        guard response == .OK, let url = panel.url else { return nil }
        let lease = MediaFileLease(url: url)
        let path = try MediaFileAccess.remember(url)
        withExtendedLifetime(lease) {}
        return path
    }
}

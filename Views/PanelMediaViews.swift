import SwiftUI
import AVKit
import SSSwiftUIGIFView

private struct MissingMedia: View {
    let key: String
    var error: String?
    var body: some View {
        ZStack { Color.black; Text(LocalizedStringKey(key)).foregroundStyle(.white).padding() }
            .help(error ?? "")
    }
}

struct PanelImageContent: View {
    let path: String
    @StateObject private var loading = PanelMediaLoadState<DecodedPanelImage>()

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                if let image = loading.value {
                    Image(decorative: image.image, scale: 1).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else { MissingMedia(key: "Image_not_found", error: loading.error) }
            }
        }
        .task(id: path) {
            guard !path.isEmpty else { loading.clear(); return }
            await loading.load { try await PanelImageLoader.shared.load(path: path) }
        }
        .onDisappear { loading.clear() }
    }
}

struct PanelGIFContent: View {
    let path: String
    @StateObject private var loading = PanelMediaLoadState<MediaFileLease>()

    var body: some View {
        ZStack {
            Color.black
            if let lease = loading.value { SwiftUIGIFPlayerView(gifURL: lease.url).allowsHitTesting(false) }
            else { MissingMedia(key: "Gif_not_found", error: loading.error) }
        }
        .task(id: path) {
            guard !path.isEmpty else { loading.clear(); return }
            await loading.load {
                let access = try MediaFileAccess.open(path)
                _ = try await PanelImageLoader.shared.load(path: path)
                try Task.checkCancellation()
                return access
            }
        }
        .onDisappear { loading.clear() }
    }
}

struct PanelVideoContent: View {
    let path: String
    @StateObject private var playback = VideoPlaybackController()
    var body: some View {
        ZStack {
            Color.black
            if path.isEmpty || playback.error != nil { MissingMedia(key: "Video_not_found", error: playback.error) }
            else { VideoPlayer(player: playback.player) }
        }
        .task(id: path) { playback.load(path: path) }
        .onDisappear { playback.stop() }
    }
}

struct PanelWebContent: View {
    let path: String
    @State private var error: WebLoadFailure?
    var body: some View {
        ZStack {
            Color.black
            if let url = MediaSource.remoteURL(path) {
                WebView(url: url, errorMessage: $error).allowsHitTesting(false)
            } else { MissingMedia(key: "Web_page_not_found") }
            if let error, error.url == MediaSource.remoteURL(path) { MissingMedia(key: "Web_page_not_found", error: error.message) }
        }
    }
}


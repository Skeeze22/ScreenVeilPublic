import AVKit
import Combine


@MainActor
final class VideoPlaybackController: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var error: String?
    private var loadedPath: String?
    private var lease: MediaFileLease?
    private var observation: NSKeyValueObservation?

    func load(path: String) {
        guard loadedPath != path else { return }
        stop()
        loadedPath = path; error = nil
        guard !path.isEmpty else { return }
        do {
            let url: URL
            if let remote = MediaSource.remoteURL(path) { url = remote }
            else { let access = try MediaFileAccess.open(path); lease = access; url = access.url }
            let item = AVPlayerItem(url: url)
            player.replaceCurrentItem(with: item)
            observation = item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] _, _ in
                Task { @MainActor in
                    guard let self, let item, self.player.currentItem === item, item.status == .failed else { return }
                    self.error = item.error?.localizedDescription ?? String(localized: "Video_not_found")
                    self.player.pause()
                }
            }
            player.isMuted = true
            player.play()
        } catch { self.error = error.localizedDescription }
    }

    func stop() {
        observation = nil
        player.pause(); player.replaceCurrentItem(with: nil)
        lease = nil; loadedPath = nil
    }

    deinit { observation?.invalidate(); player.pause() }
}

import Foundation

enum MediaSource: Equatable {
    case localFile(String)
    case remote(URL)
    case invalidRemote(String)

    init?(serialized: String) {
        guard !serialized.isEmpty else { return nil }
        if let url = Self.remoteURL(serialized) { self = .remote(url) }
        else if serialized.lowercased().hasPrefix("https://") || serialized.lowercased().hasPrefix("http://") { self = .invalidRemote(serialized) }
        else { self = .localFile(serialized) }
    }

    var serialized: String {
        switch self { case .localFile(let path): path; case .remote(let url): url.absoluteString; case .invalidRemote(let value): value }
    }

    static func remoteURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    static func fileURL(_ path: String) -> URL {
        if path.hasPrefix("file://"), let url = URL(string: path), url.isFileURL { return url }
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        let legacyPath = path.removingPercentEncoding ?? path
        return URL(fileURLWithPath: legacyPath)
    }
}

/// Удерживайте доступ, пока файл нужен AVPlayer, GIF-плееру или загрузчику изображения
final class MediaFileLease {
    let url: URL
    private let scoped: Bool

    init(url: URL) {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if scoped { url.stopAccessingSecurityScopedResource() }
    }
}

enum MediaFileAccess {
    private static let bookmarksKey = "media.securityScopedBookmarks"

    static func remember(_ url: URL, defaults: UserDefaults = .standard) throws -> String {
        let data = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                        includingResourceValuesForKeys: nil, relativeTo: nil)
        var bookmarks = defaults.dictionary(forKey: bookmarksKey) as? [String: Data] ?? [:]
        bookmarks[url.path] = data
        defaults.set(bookmarks, forKey: bookmarksKey)
        return url.path
    }

    static func open(_ path: String, defaults: UserDefaults = .standard) throws -> MediaFileLease {
        let bookmarks = defaults.dictionary(forKey: bookmarksKey) as? [String: Data] ?? [:]
        let literalURL = path.hasPrefix("file://") ? (URL(string: path) ?? URL(fileURLWithPath: path)) : URL(fileURLWithPath: path)
        let originalURL = bookmarks[literalURL.path] != nil ? literalURL : MediaSource.fileURL(path)
        var url = originalURL
        if let data = bookmarks[originalURL.path] {
            var stale = false
            url = try URL(resolvingBookmarkData: data, options: .withSecurityScope,
                          relativeTo: nil, bookmarkDataIsStale: &stale)
            let lease = MediaFileLease(url: url)
            if stale {
                // При перемещении файла сохраняем также исходный ключ поиска.
                let refreshed = try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                                    includingResourceValuesForKeys: nil, relativeTo: nil)
                var updated = bookmarks
                updated[originalURL.path] = refreshed
                defaults.set(updated, forKey: bookmarksKey)
            }
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw CocoaError(.fileReadNoPermission)
            }
            return lease
        }
        let lease = MediaFileLease(url: url)
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return lease
    }
}

enum MediaInputKind: Hashable { case link, file }

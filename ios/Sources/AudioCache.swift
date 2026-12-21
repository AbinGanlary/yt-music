import Foundation
import Network
import os

/// Recently played songs kept on the phone (in Caches, which iOS may clear when it runs short of space), so playing one
/// again starts at once with no network. When the folder grows past the limit, the songs played longest ago go first.
final class AudioCache: @unchecked Sendable {
    static let shared = AudioCache()

    let dir: URL
    private let onWiFi = OSAllocatedUnfairLock(initialState: false)
    private let monitor = NWPathMonitor()

    /// Settings → Playback: keep recently played songs, and how many megabytes they may take.
    static var enabled: Bool { UserDefaults.standard.object(forKey: "audioCacheOn") as? Bool ?? true }
    static var limitMB: Int { let v = UserDefaults.standard.integer(forKey: "audioCacheMB"); return v > 0 ? v : 500 }

    private init() {
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("audio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        monitor.pathUpdateHandler = { [onWiFi] path in
            onWiFi.withLock { $0 = path.status == .satisfied && !path.isExpensive && !path.isConstrained }
        }
        monitor.start(queue: DispatchQueue(label: "audio-cache-net"))
    }

    /// On Wi-Fi (or another network that isn't metered or in Low Data Mode): songs that streamed get kept too.
    var unmetered: Bool { onWiFi.withLock { $0 } }

    /// Where a song's file goes in the cache (it may not be there yet).
    func place(for id: String) -> URL { dir.appendingPathComponent("\(id).m4a") }

    /// The kept copy of a song, if there is one; marks it as just played, so it is the last to be cleared.
    func url(for id: String) -> URL? {
        guard Self.enabled else { return nil }
        let u = place(for: id)
        guard FileManager.default.fileExists(atPath: u.path) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: u.path)
        return u
    }

    /// Clears the oldest songs until the folder fits the limit (keeping `keep`, the song just added).
    func trim(keep: String? = nil) {
        let limit = Int64(Self.limitMB) * 1_048_576
        var files = entries()
        var total = files.reduce(Int64(0)) { $0 + $1.size }
        files.sort { $0.date < $1.date }
        for f in files where total > limit {
            if let k = keep, f.url.lastPathComponent.hasPrefix(k) { continue }
            try? FileManager.default.removeItem(at: f.url)
            total -= f.size
        }
    }

    var bytes: Int64 { entries().reduce(Int64(0)) { $0 + $1.size } }
    var count: Int { entries().count }

    func clear() {
        for f in entries() { try? FileManager.default.removeItem(at: f.url) }
    }

    private func entries() -> [(url: URL, size: Int64, date: Date)] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)) ?? []
        return list.filter { $0.pathExtension == "m4a" }.map { u in
            let v = try? u.resourceValues(forKeys: Set(keys))
            return (u, Int64(v?.fileSize ?? 0), v?.contentModificationDate ?? .distantPast)
        }
    }
}

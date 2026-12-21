import AVFoundation
import Foundation

/// Downloads a song's audio over IPv4 (the addresses are tied to the phone's IPv4 address).
///
/// A plain file comes in 1 MiB pieces, four at a time; the first piece tells how big the file is. HLS audio comes as
/// ~7 s segments, six at a time; each is an ID3 tag followed by ADTS AAC frames, which are joined and then repackaged
/// (no re-encoding) as an .m4a, so it seeks properly and can be tagged and saved like any other song.
enum Fetcher {
    static let block = 1_048_576

    /// YouTube refused the address (403 or 410): the caller asks for a fresh one.
    struct Refused: Error {}

    /// One piece of a file; nil when YouTube refused it.
    static func piece(_ url: URL, _ i: Int, total: Int) async throws -> Data? {
        let start = i * block, end = min(total, start + block) - 1
        for attempt in 0..<3 {
            do {
                let r = try await v4Request(url: url, headers: ["Range": "bytes=\(start)-\(end)", "User-Agent": mobileUA], timeout: 40)
                if r.status == 403 || r.status == 410 { return nil }
                guard r.status == 206 || r.status == 200 else { throw NSError(domain: "dl", code: r.status, userInfo: [NSLocalizedDescriptionKey: "YouTube answered \(r.status) for the audio"]) }
                if r.status == 200 { return r.body.count > start ? r.body.subdata(in: start..<min(r.body.count, end + 1)) : Data() }
                return r.body
            } catch where attempt < 2 && !(error is CancellationError) {
                try await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        return nil
    }

    /// The first piece, and the file's full size from Content-Range (0 if YouTube didn't say).
    static func first(_ url: URL) async throws -> (data: Data, total: Int)? {
        let r = try await v4Request(url: url, headers: ["Range": "bytes=0-\(block - 1)", "User-Agent": mobileUA], timeout: 40)
        if r.status == 403 || r.status == 410 { return nil }
        guard r.status == 206 || r.status == 200 else { throw NSError(domain: "dl", code: r.status, userInfo: [NSLocalizedDescriptionKey: "YouTube answered \(r.status) for the audio"]) }
        if r.status == 200 { return (r.body, r.body.count) }
        var total = 0
        if let cr = r.headers.first(where: { $0.key.lowercased() == "content-range" })?.value, let slash = cr.firstIndex(of: "/") { total = Int(cr[cr.index(after: slash)...]) ?? 0 }
        return (r.body, total)
    }

    /// Fetches the pieces in `missing` (four at a time) into `parts`. Throws Refused if YouTube refused any.
    static func pieces(_ url: URL, _ missing: [Int], total: Int, into parts: inout [Int: Data], progress: @escaping @Sendable (Int) -> Void) async throws {
        var refused = false
        var got: [Int: Data] = [:]
        try await withThrowingTaskGroup(of: (Int, Data?).self) { g in
            var next = missing.makeIterator()
            for _ in 0..<4 { if let i = next.next() { g.addTask { (i, try await piece(url, i, total: total)) } } }
            for try await (i, d) in g {
                if let d { got[i] = d; progress(got.count) } else { refused = true }
                if !refused, let n = next.next() { g.addTask { (n, try await piece(url, n, total: total)) } }
            }
        }
        parts.merge(got) { a, _ in a }
        if refused { throw Refused() }
    }

    /// The audio of every HLS segment, ID3 tags removed, joined in order (six segments at a time).
    static func segments(_ list: [URL], progress: @escaping @Sendable (Int) -> Void) async throws -> Data {
        var got = [Int: Data]()
        try await withThrowingTaskGroup(of: (Int, Data).self) { g in
            var next = list.enumerated().makeIterator()
            func add(_ e: (offset: Int, element: URL)) {
                g.addTask {
                    for attempt in 0..<3 {
                        do {
                            let r = try await v4Request(url: e.element, headers: ["User-Agent": mobileUA], timeout: 30)
                            if r.status == 403 || r.status == 410 { throw Refused() }
                            guard r.status == 200 || r.status == 206 else { throw NSError(domain: "dl", code: r.status, userInfo: [NSLocalizedDescriptionKey: "YouTube answered \(r.status) for a piece of the song"]) }
                            return (e.offset, stripID3(r.body))
                        } catch where attempt < 2 && !(error is CancellationError) && !(error is Refused) {
                            try await Task.sleep(nanoseconds: 400_000_000)
                        }
                    }
                    throw URLError(.cannotLoadFromNetwork)
                }
            }
            for _ in 0..<6 { if let e = next.next() { add(e) } }
            for try await (i, d) in g {
                got[i] = d
                progress(got.count)
                if let e = next.next() { add(e) }
            }
        }
        var out = Data()
        for i in list.indices { out.append(got[i] ?? Data()) }
        guard out.count > 2, out[out.startIndex] == 0xFF, out[out.startIndex + 1] & 0xF0 == 0xF0 else {
            throw NSError(domain: "dl", code: 1, userInfo: [NSLocalizedDescriptionKey: "The song's pieces aren't in a format this app reads"])
        }
        return out
    }

    /// A segment without its leading ID3 tag (HLS packed audio starts each segment with a timestamp tag).
    static func stripID3(_ d: Data) -> Data {
        let b = [UInt8](d.prefix(10))
        guard b.count == 10, b[0] == 0x49, b[1] == 0x44, b[2] == 0x33 else { return d }
        let size = Int(b[6] & 0x7F) << 21 | Int(b[7] & 0x7F) << 14 | Int(b[8] & 0x7F) << 7 | Int(b[9] & 0x7F)
        let skip = 10 + size + (b[5] & 0x10 != 0 ? 10 : 0)
        return skip < d.count ? d.subdata(in: d.startIndex + skip..<d.endIndex) : Data()
    }

    /// Repackages ADTS AAC as an .m4a at `dest`, without re-encoding (or re-encoded, if repackaging is refused).
    static func m4a(fromADTS adts: Data, to dest: URL) async throws {
        let src = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".aac")
        try adts.write(to: src)
        defer { try? FileManager.default.removeItem(at: src) }
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A] {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            guard let ex = AVAssetExportSession(asset: AVURLAsset(url: src), presetName: preset) else { continue }
            ex.outputURL = tmp
            ex.outputFileType = .m4a
            await ex.export()
            if ex.status == .completed {
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tmp, to: dest)
                return
            }
            try? FileManager.default.removeItem(at: tmp)
        }
        throw NSError(domain: "dl", code: 2, userInfo: [NSLocalizedDescriptionKey: "Couldn't turn the song's pieces into a file"])
    }
}

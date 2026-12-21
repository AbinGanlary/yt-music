import Foundation
import Testing
@testable import YTMusic

struct FetcherTests {
    @Test func stripsTheID3TagOffAnHLSSegment() {
        // "ID3", version 4.0, no flags, size 5 (syncsafe), 5 bytes of tag, then an ADTS sync word
        let seg = Data([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 5, 1, 2, 3, 4, 5, 0xFF, 0xF1, 0x50])
        #expect(Fetcher.stripID3(seg) == Data([0xFF, 0xF1, 0x50]))
    }
    @Test func leavesASegmentWithoutATagAlone() {
        let seg = Data([0xFF, 0xF1, 0x50, 0x80])
        #expect(Fetcher.stripID3(seg) == seg)
    }
    @Test func keepsTheCacheFolderNamesStable() {
        #expect(AudioCache.shared.place(for: "abc").lastPathComponent == "abc.m4a")
    }
}

import Foundation
import Testing
@testable import YTMusic

struct LookTests {
    @Test func coverColoursStandOutFromTheBackground() {
        let covers = [RGB(r: 0.36, g: 0, b: 0.02), RGB(r: 0.1, g: 0.1, b: 0.5), RGB(r: 1, g: 0.95, b: 0.2), RGB(r: 0.4, g: 0.9, b: 0.4)]
        for c in covers {
            for dark in [true, false] {
                #expect(c.legible(dark: dark).contrast(.background(dark: dark)) >= 3.5)
            }
        }
    }
    @Test func aColourThatAlreadyReadsWellIsLeftAlone() {
        let coral = RGB(r: 1, g: 0.42, b: 0.24)
        #expect(coral.legible(dark: true) == coral)
    }
    @Test func contrastMatchesTheStandard() {
        #expect(abs(RGB.white.contrast(.black) - 21) < 0.01)
    }
    @Test func findsTheLineBeingSung() {
        let starts: [Double?] = [5, 10, nil, 20]
        #expect(LyricSync.active(starts, at: 2) == nil)
        #expect(LyricSync.active(starts, at: 12) == 1)
        #expect(LyricSync.active(starts, at: 25) == 3)
    }
    @Test func lyricNudgeIsRememberedPerSong() {
        LyricSync.save(0.5, for: "test-nudge")
        #expect(LyricSync.nudge(for: "test-nudge") == 0.5)
        LyricSync.save(0, for: "test-nudge")
        #expect(LyricSync.nudge(for: "test-nudge") == 0)
        #expect(LyricSync.label(-1.5) == "1.5 s later")
    }
    @Test func theBackdropSwellsOnTheBeat() {
        let g = BeatGrid(bpm: 120, anchor: 1, sure: true)
        #expect(g.pulse(1.5) > 0.99)
        #expect(g.pulse(1.75) < 0.2)
    }
    @Test func minimalLookSquaresTheCorners() {
        #expect(AppLook.minimal.radius(18) == 3)
        #expect(AppLook.standard.radius(18) == 18)
    }
}

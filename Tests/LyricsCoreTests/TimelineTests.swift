import Foundation
import Testing
@testable import LyricsCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Test func multilingualLRC() {
    let lines = LRCParser.parse("""
    [ar:Unknown]
    [00:01.3][00:04.125]Blue باب
    [00:01.30]باب أزرق
    [00:01.30]Blue باب
    [00:02.00]
    [00:02.90]Still
    [00:99.00]Bad timestamp
    [01:04.002]Dawn
    [offset:+100]
    """)
    #expect(lines == [
        .init(timeMS: 1200, text: "Blue باب\nباب أزرق"),
        .init(timeMS: 1900, text: ""),
        .init(timeMS: 2800, text: "Still"),
        .init(timeMS: 4025, text: "Blue باب"),
        .init(timeMS: 63902, text: "Dawn")
    ])
}

@Test func exactLineBoundaryAndInterstitialSilence() {
    let timeline = LyricTimeline(lines: DemoLyrics.lines)
    #expect(timeline.line(at: -1) == nil)
    #expect(timeline.line(at: 2_999)?.text == DemoLyrics.lines[0].text)
    #expect(timeline.line(at: 2_750, offsetMS: 250)?.text == DemoLyrics.lines[1].text)
    #expect(timeline.line(at: 15_000) == nil)
    #expect(timeline.line(at: 17_999) == nil)
    #expect(timeline.line(at: 18_000)?.text == DemoLyrics.lines[6].text)
}

@Test func rewindAndPauseAndNewTrack() {
    var clock = PlaybackClock()
    func sample(_ track: String, _ ms: Int, _ playing: Bool, _ sampled: Double) -> PlaybackAnchor {
        .init(trackID: track, positionMS: ms, durationMS: 10_000, isPlaying: playing, sampledAt: sampled)
    }
    clock.accept(sample("a", 3000, true, 3))
    #expect(clock.anchor?.position(at: 3.154) == 3154)
    #expect(clock.anchor?.position(at: 999) == 10_000)
    clock.accept(sample("a", 8450, false, 4))
    #expect(clock.anchor?.position(at: 5.1) == 8450)
    clock.accept(sample("a", 300, true, 5.5))
    #expect(clock.anchor?.position(at: 6) == 800)
    clock.accept(sample("b", 0, true, 6.2))
    let acceptedStale = clock.accept(sample("a", 1010, true, 5.9))
    #expect(!acceptedStale)
    #expect(clock.anchor?.trackID == "b")
    clock.invalidate()
    #expect(clock.anchor == nil)
}

@Test func networkMidpointAndAuthoritativeDriftCorrection() {
    let first = PlaybackAnchor(trackID: "original", positionMS: 5000, durationMS: 10000, isPlaying: true,
                               requestStartedAt: 10.0, responseReceivedAt: 10.4)
    #expect(first?.position(at: 10.4) == 5200)
    let next = PlaybackAnchor(trackID: "original", positionMS: 5800, durationMS: 10000, isPlaying: true, sampledAt: 11)
    var clock = PlaybackClock()
    if let first { clock.accept(first) }
    #expect(clock.anchor?.position(at: 11) == 5800)
    clock.accept(next)
    let corrected = PlaybackAnchor(trackID: "original", positionMS: 5900, durationMS: 10000, isPlaying: true, sampledAt: 11.3)
    #expect(clock.anchor?.position(at: 11.3) == 6100)
    clock.accept(corrected)
    #expect(clock.anchor?.position(at: 11.3) == 5900)
    #expect(PlaybackAnchor(trackID: "invalid", positionMS: 0, durationMS: 10000, isPlaying: true,
                           requestStartedAt: 5, responseReceivedAt: 4) == nil)
    #expect(PlaybackAnchor(trackID: "invalid", positionMS: 0, durationMS: 10000, isPlaying: true,
                           requestStartedAt: -.greatestFiniteMagnitude, responseReceivedAt: .greatestFiniteMagnitude) == nil)
    let invalid = PlaybackAnchor(trackID: "invalid", positionMS: 0, durationMS: 10000,
                                 isPlaying: true, sampledAt: .infinity)
    let acceptedInvalid = clock.accept(invalid)
    #expect(!acceptedInvalid)
}

@Test func offsetKeepsOnlyTheCueActiveAtTimelineStart() {
    let timeline = LyricTimeline(lines: LRCParser.parse("""
    [offset:+2000]
    [00:00.500]Old cue
    [00:01.000]Current cue
    [00:01.000]السطر الحالي
    [00:03.000]Next cue
    """))
    #expect(timeline.line(at: 0)?.text == "Current cue\nالسطر الحالي")
    #expect(timeline.line(at: 1000)?.text == "Next cue")
}

@Test func silenceAndExactZeroOverrideOlderCues() {
    let silence = LyricTimeline(lines: LRCParser.parse("""
    [offset:+2000]
    [00:00.500]Old cue
    [00:01.000]
    """))
    #expect(silence.line(at: 0) == nil)
    let exact = LyricTimeline(lines: LRCParser.parse("""
    [offset:+2000]
    [00:01.000]Old cue
    [00:02.000]At zero
    """))
    #expect(exact.line(at: 0)?.text == "At zero")
}

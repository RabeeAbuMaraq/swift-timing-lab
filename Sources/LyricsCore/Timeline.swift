import Foundation

public struct LyricLine: Codable, Hashable, Sendable {
    public let timeMS: Int
    public let text: String

    public init(timeMS: Int, text: String) {
        self.timeMS = timeMS
        self.text = text
    }
}

public struct LyricTimeline: Sendable {
    public let lines: [LyricLine]

    public init(lines: [LyricLine]) {
        // Stable sort preserves the author's ordering for simultaneous bilingual lines.
        var combined: [LyricLine] = []
        var seen = Set<String>()
        for line in lines.sorted(by: { $0.timeMS < $1.timeMS }) {
            if let previous = combined.last, previous.timeMS == line.timeMS {
                guard !line.text.isEmpty, seen.insert(line.text).inserted else { continue }
                let text = previous.text.isEmpty ? line.text : previous.text + "\n" + line.text
                combined[combined.count - 1] = LyricLine(timeMS: line.timeMS, text: text)
            } else {
                combined.append(line)
                seen = [line.text]
            }
        }
        self.lines = combined
    }

    /// A positive offset shows lines early. An empty cue ends the preceding phrase.
    public func line(at positionMS: Int, offsetMS: Int = 0) -> LyricLine? {
        let (sum, overflow) = positionMS.addingReportingOverflow(offsetMS)
        let target = overflow ? (offsetMS > 0 ? Int.max : Int.min) : sum
        var low = 0
        var high = lines.count
        while low < high {
            let mid = low + (high - low) / 2
            if lines[mid].timeMS <= target {
                low = mid + 1
            } else {
                high = mid
            }
        }
        guard low > 0, !lines[low - 1].text.isEmpty else { return nil }
        return lines[low - 1]
    }
}

public enum LRCParser {
    public static func parse(_ source: String) -> [LyricLine] {
        var cues: [LyricLine] = []
        var offset = 0
        for raw in source.replacingOccurrences(of: "\u{feff}", with: "").components(separatedBy: .newlines) {
            var remaining = raw.trimmingCharacters(in: .whitespaces)[...]
            var starts: [Int] = []
            while remaining.first == "[", let end = remaining.firstIndex(of: "]") {
                let tag = remaining[remaining.index(after: remaining.startIndex)..<end]
                if let start = milliseconds(tag) {
                    starts.append(start)
                } else if tag.lowercased().hasPrefix("offset:"), let value = Int(tag.dropFirst(7)), (-3_600_000...3_600_000).contains(value) {
                    offset = value
                } else {
                    break
                }
                remaining = remaining[remaining.index(after: end)...]
            }
            let text = remaining.trimmingCharacters(in: .whitespaces)
            cues.append(contentsOf: starts.map { LyricLine(timeMS: $0, text: text) })
        }
        let adjusted = LyricTimeline(lines: cues).lines.map {
            LyricLine(timeMS: $0.timeMS - offset, text: $0.text)
        }
        let future = adjusted.drop(while: { $0.timeMS < 0 })
        guard let lastPast = adjusted.prefix(while: { $0.timeMS < 0 }).last,
              future.first?.timeMS != 0 else { return Array(future) }
        return [LyricLine(timeMS: 0, text: lastPast.text)] + future
    }

    private static func milliseconds(_ tag: Substring) -> Int? {
        let clock = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard clock.count == 2, !clock[0].isEmpty, clock[0].count <= 5,
              clock[0].allSatisfy({ $0.isASCII && $0.isNumber }), let minutes = Int(clock[0]) else { return nil }
        let secondsPart = clock[1].split(separator: ".", omittingEmptySubsequences: false)
        guard !secondsPart.isEmpty, secondsPart.count <= 2, secondsPart[0].count == 2,
              secondsPart[0].allSatisfy({ $0.isASCII && $0.isNumber }),
              let seconds = Int(secondsPart[0]), seconds < 60 else { return nil }
        var fraction = 0
        if secondsPart.count == 2 {
            let digits = secondsPart[1]
            guard !digits.isEmpty, digits.count <= 3, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = Int(digits) else { return nil }
            fraction = value * [100, 10, 1][digits.count - 1]
        }
        return (minutes * 60 + seconds) * 1_000 + fraction
    }
}

public struct PlaybackAnchor: Equatable, Sendable {
    public let trackID: String
    public let positionMS: Int
    public let durationMS: Int
    public let isPlaying: Bool
    public let sampledAt: TimeInterval

    /// sampledAt uses the same monotonic clock as position(at:).
    public init(trackID: String, positionMS: Int, durationMS: Int, isPlaying: Bool, sampledAt: TimeInterval) {
        self.trackID = trackID
        self.durationMS = max(0, durationMS)
        self.positionMS = min(max(0, positionMS), self.durationMS)
        self.isPlaying = isPlaying
        self.sampledAt = sampledAt
    }

    /// When a remote provider returns a position without a sample timestamp, use the request midpoint.
    /// Under the assumption that the observation happened during this request, uncertainty is at most half its RTT.
    public init?(trackID: String, positionMS: Int, durationMS: Int, isPlaying: Bool,
                 requestStartedAt: TimeInterval, responseReceivedAt: TimeInterval) {
        let roundTrip = responseReceivedAt - requestStartedAt
        guard roundTrip.isFinite, roundTrip >= 0 else { return nil }
        self.init(trackID: trackID, positionMS: positionMS, durationMS: durationMS, isPlaying: isPlaying,
                  sampledAt: requestStartedAt + roundTrip / 2)
    }

    public func position(at now: TimeInterval) -> Int {
        guard isPlaying, now.isFinite, sampledAt.isFinite, now > sampledAt else { return positionMS }
        let elapsed = ((now - sampledAt) * 1_000).rounded()
        guard elapsed < Double(durationMS - positionMS) else { return durationMS }
        return positionMS + Int(elapsed)
    }
}

public struct PlaybackClock: Sendable {
    public private(set) var anchor: PlaybackAnchor?

    public init() {}

    /// Install each authoritative sample immediately. Older asynchronous requests cannot undo a seek or track change.
    @discardableResult public mutating func accept(_ sample: PlaybackAnchor) -> Bool {
        guard sample.sampledAt.isFinite else { return false }
        if let anchor, sample.sampledAt < anchor.sampledAt { return false }
        anchor = sample
        return true
    }

    /// Clear on disconnect or lifecycle invalidation. Resample on activation.
    public mutating func invalidate() { anchor = nil }
}

public enum DemoLyrics {
    public static let lines: [LyricLine] = LRCParser.parse("""
    [00:00.00]A blue cup waits beside the window
    [00:03.00]فوق الطاولة دفتر أزرق
    [00:06.00]A little rain drums on the sill
    [00:09.00]أكتب سطرًا وأترك للضوء مكانًا
    [00:12.00]One small word بين سطرين
    [00:15.00]
    [00:18.00]تفتح الريح صفحة جديدة
    [00:21.00]I fold the morning into paper
    """)
}

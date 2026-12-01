# Timing Lab · Swift timeline engine

A Swift package for finding the text cue that belongs at a given playback position. It came out of my iPhone timing experiment, where I needed to keep a local test timeline consistent through pauses, seeks, and delayed playback samples.

This repository is the standalone timing engine. It runs offline with original sample text. It does not depend on an account, a streaming service, or a connected CarPlay receiver.

## Try it

Use Swift 6 or later, then run:

```sh
swift test
swift run timing-lab 3000 15000 18000
```

The command prints the active cue at each supplied millisecond position using the original bilingual demo. At 15,000 ms it prints (silence).

The tests cover bilingual cues at the same timestamp, empty cues between phrases, offsets, seeks, pauses, and stale playback samples.

```swift
import LyricsCore

let timeline = LyricTimeline(lines: LRCParser.parse("""
[00:01.00]Blue door
[00:01.00]باب أزرق
[00:02.50]
"""))

print(timeline.line(at: 1_200)?.text ?? "")
```

## How it works

[Timeline.swift](Sources/LyricsCore/Timeline.swift) parses timed cues, joins distinct lines with the same timestamp, and uses binary search to find the latest cue. An empty cue clears the preceding phrase. A playback anchor estimates position from the sample time, and the clock rejects older samples that would move it backward after a newer update.

The engine tests cover local timing logic. Update cadence on an iPhone or CarPlay Dashboard is a separate integration question.

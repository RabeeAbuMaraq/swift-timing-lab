import Foundation
import LyricsCore

@main
struct TimingLab {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--help"] {
            print("Usage: swift run timing-lab [elapsed-ms ...]")
            print("Displays cues from the included timeline. The default samples cover a cue change and a silent interval.")
            return
        }
        var samples = [0, 3_000, 15_000, 18_000]
        if !arguments.isEmpty {
            samples = []
            for value in arguments {
                guard let milliseconds = Int(value), milliseconds >= 0 else {
                    let message = "Expected a nonnegative millisecond value, received \(value).\n"
                    FileHandle.standardError.write(Data(message.utf8))
                    exit(2)
                }
                samples.append(milliseconds)
            }
        }
        let timeline = LyricTimeline(lines: DemoLyrics.lines)
        for sample in samples {
            let cue = timeline.line(at: sample)?.text.replacingOccurrences(of: "\n", with: " / ") ?? "(silence)"
            print("\(sample) ms  \(cue)")
        }
    }
}

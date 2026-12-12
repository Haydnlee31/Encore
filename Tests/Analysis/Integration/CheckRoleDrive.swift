import Foundation

@main
struct CheckRoleDrive {
    static func measure(_ frames: [AudioFeatures], options: Experiments) -> AnalysisMetrics {
        var director = Direction()
        var peakVoice: Float = 0
        var active = 0
        var forward = 0
        var first: Double?
        for frame in frames {
            let moment = director.update(frame, options: options)
            peakVoice = max(peakVoice, moment.voice)
            if moment.voice > 0.08 {
                active += 1
                if first == nil { first = frame.time }
            }
            if moment.step > 0.5 { forward += 1 }
        }
        return ["frames": frames.count, "maxVoice": roundedMetric(Double(peakVoice)),
                "voiceAbove008": active, "forwardFraction": fraction(forward, frames.count),
                "firstVoiceSeconds": first.map { roundedMetric($0) as Any } ?? NSNull()]
    }

    static func main() throws {
        var report: AnalysisMetrics = [:]
        var failures: [String] = []
        func record(_ name: String, _ samples: [Float], _ rate: Double, singing: Bool? = nil) {
            let run = AnalysisRun(samples: samples, sampleRate: rate)
            let normal = measure(run.frames, options: .standard)
            let fallback = measure(run.frames, options: Experiments.standard.subtracting(.parts))
            report[name] = ["standard": normal, "withoutParts": fallback]
            if let singing, let count = normal["voiceAbove008"] as? Int, singing != (count > 0) {
                failures.append("Unexpected director singing control: \(name)")
            }
        }
        let fixtures = AnalysisFixtures(seed: 0xC48713, variation: true, transpose: exp2(1.0 / 12))
        for part in FixturePart.allCases {
            let melody = fixtures.melody(part).mix
            record("melody_\(part.rawValue)", melody.pcm, melody.rate, singing: part == .vocal)
        }
        let bend = fixtures.parts([.guitar], bend: true).mix
        record("guitarBend", bend.pcm, bend.rate, singing: false)
        let speech = fixtures.control("speech")
        record("speechLike", speech.pcm, speech.rate)
        let mix = "Resources/Soundcheck.wav"
        let manager = FileManager.default
        if manager.fileExists(atPath: mix) {
            let audio = try readMono(mix)
            record("soundcheck", audio.samples, audio.sampleRate, singing: false)
            if manager.contentsEqual(atPath: mix, andPath: ".work/music/Soundcheck.wav") {
                for part in ["bass", "drums", "guitar", "keys"] {
                    let path = ".work/music/\(part).wav"
                    guard manager.fileExists(atPath: path) else { continue }
                    let stem = try readMono(path)
                    record("isolated_\(part)", stem.samples, stem.sampleRate, singing: false)
                    if part == "guitar" {
                        record("muted_guitar", zip(audio.samples, stem.samples).map(-), audio.sampleRate)
                    }
                }
            }
        }
        report["failedChecks"] = failures
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: "Evidence/analysis-director.json"), options: .atomic)
        print("Wrote Evidence/analysis-director.json")
        for failure in failures { print("FAIL: \(failure)") }
        if !failures.isEmpty { exit(1) }
    }
}

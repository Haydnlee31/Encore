import Foundation

private struct Benchmark {
    var cost = AnalysisCost()
    var failures: [String] = []

    mutating func analyze(_ mix: FixtureMix) -> AnalysisRun {
        let run = AnalysisRun(samples: mix.pcm, sampleRate: mix.rate)
        cost.add(run)
        return run
    }

    mutating func suite(_ fixtures: AnalysisFixtures) -> AnalysisMetrics {
        var rhythms: AnalysisMetrics = [:]
        var scenarios: AnalysisMetrics = [:]
        var controls: AnalysisMetrics = [:]
        var ambiguity: AnalysisMetrics = [:]
        var roles: AnalysisMetrics = [:]
        var contours: AnalysisMetrics = [:]
        var drums = KitScore()
        var baseline = KitScore()
        let rates: [Double] = fixtures.variation ? [44_100, 48_000, 32_000, 96_000, 44_100] : [48_000, 44_100, 48_000, 44_100, 48_000]
        for (index, tempo) in [60, 90, 120, 150, 180].enumerated() {
            let mix = fixtures.groove("steady", tempo: Double(tempo), rate: rates[index])
            let run = analyze(mix)
            let result = run.rhythm(mix.beats)
            rhythms["steady\(tempo)"] = result.merging(["sampleRate": mix.rate]) { old, _ in old }
            drums.add(mix.hits, run.hits)
            baseline.add(mix.hits, run.baseline)
            let phase = result["phaseAfterLock"] as? AnalysisMetrics
            let p95 = phase?["p95AbsoluteMs"] as? Double ?? .infinity
            if result["lockSeconds"] is NSNull || p95 >= 100 {
                failures.append("No stable lock at \(tempo) BPM, seed \(fixtures.seed)")
            }
            if tempo == 120 {
                var random = FixtureNoise(state: fixtures.seed)
                let offset = Int((7.5 + random.next() * 3) * mix.rate)
                let start = Double(offset) / mix.rate
                let seek = AnalysisRun(samples: Array(mix.pcm.dropFirst(offset)), sampleRate: mix.rate)
                let beats = mix.beats.filter { $0 >= start }.map { $0 - start }
                cost.add(seek)
                rhythms["randomSeek120"] = seek.rhythm(beats).merging(["offset": roundedMetric(start)]) { old, _ in old }
            }
        }
        for (scenario, tempo) in [("meter", 119), ("swing", 96), ("drift", 103), ("offbeats", 134), ("change", 90)] {
            let mix = fixtures.groove(scenario, tempo: Double(tempo), rate: fixtures.variation ? 48_000 : 44_100)
            let run = analyze(mix)
            if scenario == "change" {
                rhythms["beforeChange90"] = run.rhythm(mix.beats.filter { $0 < 10 })
                rhythms["afterChange151"] = run.rhythm(mix.beats.filter { $0 >= 10 })
            } else {
                rhythms[scenario] = run.rhythm(mix.beats)
            }
            drums.add(mix.hits, run.hits)
            baseline.add(mix.hits, run.baseline)
        }
        var challenge = KitScore()
        var simple = KitScore()
        for scenario in ["kit", "toms", "roll", "flams", "doubleKick", "kickOnly", "sineBursts", "stops"] {
            let mix = fixtures.challenge(scenario)
            let run = analyze(mix)
            var score = KitScore()
            score.add(mix.hits, run.hits)
            scenarios[scenario] = score.metrics["all"]
            if scenario == "sineBursts" {
                let grid = mix.hits.map(\.time)
                let slower = grid.indices.filter { $0.isMultiple(of: 2) }.map { grid[$0] }
                ambiguity["samePCMAs120"] = run.rhythm(grid)
                ambiguity["samePCMAs60"] = run.rhythm(slower)
            } else {
                challenge.add(mix.hits, run.hits)
                simple.add(mix.hits, run.baseline)
            }
            if scenario == "stops" {
                var gaps = 0
                var extras = 0
                for (previous, next) in zip(mix.hits, mix.hits.dropFirst()) where next.time - previous.time > 1 {
                    gaps += 1
                    extras += run.hits.filter { $0.hit.time > previous.time + 0.09 && $0.hit.time < next.time - 0.045 }.count
                }
                controls["pauses"] = ["count": gaps, "unexpectedDrums": extras]
            }
            if scenario == "kickOnly" || scenario == "roll" {
                controls[scenario] = run.activity()
                let metrics = score.metrics["all"] as? AnalysisMetrics
                if (metrics?["recall"] as? Double ?? 0) < 0.80 { failures.append("Weak \(scenario) recall") }
            }
        }
        let fill = fixtures.maskedFill()
        let playedFill = analyze(fill)
        var dense = KitScore()
        var denseBaseline = KitScore()
        dense.add(fill.hits, playedFill.hits)
        denseBaseline.add(fill.hits, playedFill.baseline)
        let masked: AnalysisMetrics = ["drums": dense.metrics, "baseline": denseBaseline.metrics,
                                       "rhythm": playedFill.rhythm(fill.beats), "activity": playedFill.activity()]
        let mixed = drums.metrics["all"] as? AnalysisMetrics
        if (mixed?["precision"] as? Double ?? 0) < 0.72 || (mixed?["recall"] as? Double ?? 0) < 0.67 {
            failures.append("Mixed exact-voice accuracy regressed, seed \(fixtures.seed)")
        }
        let mute = fixtures.drumMute()
        let continuous = analyze(mute)
        controls["drumMute"] = continuous.activity(from: 6.4, until: 11.1)
        rhythms["afterDrumMute120"] = continuous.rhythm(mute.beats.filter { $0 > 11 })
        if continuous.frames.contains(where: { $0.time > 8.6 && $0.time < 11 && ($0.confidence > 0 || $0.isSilent || !$0.hits.isEmpty) }) {
            failures.append("Drum mute retained stale pulse or lost the sustained chord")
        }
        for scenario in ["subBass", "abruptSub", "speech", "freePiano", "pianoPulse", "silence", "noise"] {
            let mix = fixtures.control(scenario)
            let run = analyze(mix)
            controls[scenario] = run.activity()
            if !mix.beats.isEmpty { rhythms[scenario] = run.rhythm(mix.beats) }
            if ["subBass", "abruptSub", "silence", "noise"].contains(scenario),
               !run.hits.isEmpty || run.frames.contains(where: { $0.confidence >= 0.5 }) {
                failures.append("Detected drums or pulse in \(scenario), seed \(fixtures.seed)")
            }
        }
        let parts = FixturePart.allCases
        for part in parts {
            let melody = fixtures.melody(part)
            let played = analyze(melody.mix)
            let contour = played.contour(melody.notes, part: part)
            contours[part.rawValue] = contour
            if (contour["within50Cents"] as? Double ?? 0) < 0.85 {
                failures.append("Weak clean pitch tracking for \(part.rawValue), seed \(fixtures.seed)")
            }
            roles["melody_\(part.rawValue)"] = played.activity()
            let solo = fixtures.parts([part])
            let run = analyze(solo.mix)
            roles["solo_\(part.rawValue)"] = run.activity(pitch: solo.pitch)
            let mute = fixtures.parts(parts.filter { $0 != part })
            roles["muted_\(part.rawValue)"] = analyze(mute.mix).activity()
        }
        roles["full"] = analyze(fixtures.parts(parts).mix).activity()
        let bend = analyze(fixtures.parts([.guitar], bend: true).mix)
        roles["guitarBend"] = bend.activity()
        if bend.frames.contains(where: { $0.vocal > 0.35 }) { failures.append("Guitar bend triggered vocal") }
        let sequence: [FixturePart] = [.bass, .keys, .guitar, .vocal, .guitar]
        let swap = sequence.flatMap { fixtures.parts([$0]).mix.pcm }
        let run = AnalysisRun(samples: swap, sampleRate: 48_000)
        cost.add(run)
        for (index, part) in sequence.enumerated() {
            let start = Double(index) * 2.8
            roles["swap\(index)_\(part.rawValue)"] = run.activity(from: start, until: start + 2.8)
        }
        return ["seed": fixtures.seed, "transpose": fixtures.transpose, "rhythm": rhythms, "mixedDrums": drums.metrics,
                "mixedBaseline": baseline.metrics, "challenge": scenarios, "challengeDrums": challenge.metrics,
                "challengeBaseline": simple.metrics, "controls": controls, "roles": roles, "contours": contours,
                "octaveProbe": ambiguity, "maskedFill": masked, "hopCost": hopCost(samples: swap)]
    }

    mutating func oscillatorSweep() -> AnalysisMetrics {
        var report: AnalysisMetrics = [:]
        for rate: Double in [32_000, 44_100, 48_000, 96_000] {
            var falseAttacks = 0
            var badBursts = 0
            var pairs = 0
            for frequency in 31...82 {
                for phase in 0..<8 {
                    let offset = Int(rate * (0.12 + 0.0006 * Double(phase)))
                    var steady = [Float](repeating: 0, count: offset)
                    var burst = steady
                    for index in 0..<Int(rate * 0.26) {
                        let time = Double(index) / rate
                        let value = 0.29 * sin(2 * .pi * (Double(frequency) * time + Double(phase) / 16))
                        steady.append(Float(value))
                        burst.append(Float(value * exp(-time / 0.075)))
                    }
                    let held = MusicAnalyzer(sampleRate: rate).process(steady)
                    let taps = MusicAnalyzer(sampleRate: rate).process(burst).flatMap(\.hits)
                    if held.contains(where: { !$0.hits.isEmpty }) { falseAttacks += 1 }
                    if taps.count != 1 || taps.first?.voice != .kick { badBursts += 1 }
                    pairs += 1
                }
            }
            report[String(Int(rate))] = ["pairs": pairs, "sustainedWithHits": falseAttacks,
                                         "burstsWithoutExactlyOneKick": badBursts]
            if falseAttacks > 0 || badBursts > 0 { failures.append("Sub-bass discrimination failed at \(rate) Hz") }
        }
        return report
    }

    func hopCost(samples: [Float]) -> AnalysisMetrics {
        let run = AnalysisRun(samples: samples, sampleRate: 48_000, chunks: [240])
        precondition(run.processing.count == run.frames.count)
        var withPitch: [Double] = []
        var fastOnly: [Double] = []
        for index in run.frames.indices where !run.frames[index].isSilent {
            let microseconds = 1_000 * run.processing[index]
            if (index + 1).isMultiple(of: 4) { withPitch.append(microseconds) }
            else { fastOnly.append(microseconds) }
        }
        func distribution(_ costs: [Double]) -> AnalysisMetrics {
            ["count": costs.count, "p50Us": percentile(costs, 0.50), "p95Us": percentile(costs, 0.95),
             "p99Us": percentile(costs, 0.99)]
        }
        return ["fastOnly": distribution(fastOnly), "fastAndTonal": distribution(withPitch)]
    }

    mutating func streamingChecks() throws -> AnalysisMetrics {
        let fixtures = AnalysisFixtures(seed: 301, variation: false)
        var mix = fixtures.challenge("stops")
        mix.pcm += [Float](repeating: 0, count: Int(mix.rate * 2))
        let whole = AnalysisRun(samples: mix.pcm, sampleRate: mix.rate, chunks: [mix.pcm.count])
        let jitter = AnalysisRun(samples: mix.pcm, sampleRate: mix.rate, chunks: [1, 239, 3, 1009, 444, 27, 8192])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let identical = try encoder.encode(whole.frames) == encoder.encode(jitter.frames)
        let silent = whole.frames.suffix(100).allSatisfy { $0.isSilent && $0.confidence == 0 && $0.hits.isEmpty }
        let malformed = AnalysisRun(samples: [.nan, .infinity, -.infinity] + mix.pcm.prefix(6_000), sampleRate: mix.rate)
        let empty = MusicAnalyzer(sampleRate: 48_000).process([]).isEmpty
        if !identical || !silent || !empty { failures.append("Packet independence or silence recovery failed") }
        let rates: [Double] = [8_000, 16_000, 22_050, 32_000, 44_100, 48_000, 88_200, 96_000, 192_000]
        for rate in rates {
            let samples = (0..<Int(rate * 0.4)).map { Float(0.08 * sin(2 * .pi * 220 * Double($0) / rate)) }
            let run = AnalysisRun(samples: samples, sampleRate: rate, chunks: [13, 713, 5, 2_109])
            if run.frames.last?.isSilent != false { failures.append("No response at \(rate) Hz") }
        }
        return ["identicalFramesWithJitter": identical, "frames": whole.frames.count,
                "silentTailCleared": silent, "nonfiniteInputFramesChecked": malformed.frames.count,
                "emptyInputEmitsNothing": empty, "sampleRatesChecked": rates, "levelStep": levelStep()]
    }

    mutating func levelStep() -> AnalysisMetrics {
        let rate = 48_000.0
        let amplitudes: [Double] = [0, 0.23] + Array(repeating: 0.023, count: 7) + [0.00037, 0, 0.00037]
        var mix = FixtureMix(rate: rate, seconds: Double(amplitudes.count), seed: 7)
        for index in mix.pcm.indices {
            let amplitude = amplitudes[index / Int(rate)]
            mix.pcm[index] = Float(amplitude * sin(2 * .pi * 220 * Double(index) / rate))
        }
        let run = analyze(mix)
        let onset = run.frames.first { !$0.isSilent }?.time ?? .infinity
        let release = run.frames.first { $0.time > 10 && $0.isSilent }?.time ?? .infinity
        let stable = run.frames.allSatisfy { frame in
            if frame.time > 1.02 && frame.time < 10 { return !frame.isSilent }
            if frame.time > 10.2 || frame.time < 1 { return frame.isSilent }
            return true
        }
        let early = run.frames.first { $0.time >= 2.8 }!.loudness
        let late = run.frames.first { $0.time >= 8.8 }!.loudness
        if !stable || late < early + 0.25 { failures.append("Silence hysteresis or relative loudness recovery failed") }
        return ["stableHysteresis": stable, "onsetDelayMs": onset.isFinite ? roundedMetric((onset - 1) * 1_000) as Any : NSNull(),
                "releaseDelayMs": release.isFinite ? roundedMetric((release - 10) * 1_000) as Any : NSNull(),
                "loudnessAfter20dBCutAt800ms": roundedMetric(Double(early)), "loudnessAt6800ms": roundedMetric(Double(late))]
    }
}

@main
struct CheckAnalysis {
    static func main() throws {
        let args = CommandLine.arguments
        let referenceOnly = args.contains("--reference-only")
        let demoOnly = args.contains("--demo-only")
        let prefix = referenceOnly || demoOnly ? ".work/analysis/trial" : "Evidence/analysis"
        let directory = args.first(where: { $0.hasPrefix("--reference=") }).map { String($0.dropFirst(12)) } ?? ".work/music"
        var benchmark = Benchmark()
        var report: AnalysisMetrics = ["settings": ["hopMsApprox": 5, "chunkSamples": 512, "drumToleranceMs": 45,
                                                   "activityThreshold": 0.35, "beatConfidenceThreshold": 0.5,
                                                   "platform": ProcessInfo.processInfo.operatingSystemVersionString]]
        if !demoOnly {
            report["streaming"] = try benchmark.streamingChecks()
            report["reference"] = benchmark.suite(AnalysisFixtures(seed: 0xDEC1B3, variation: false))
            if !referenceOnly {
                report["withheld"] = benchmark.suite(AnalysisFixtures(seed: 0xAF13D8, variation: true))
                report["audit"] = benchmark.suite(AnalysisFixtures(seed: 0xC48713, variation: true, transpose: exp2(1.0 / 12)))
                report["oscillatorSweep"] = benchmark.oscillatorSweep()
            }
            report["performance"] = benchmark.cost.metrics
        }
        report["soundcheck"] = try checkSoundcheck(mix: "Resources/Soundcheck.wav", reference: directory,
                                                   trace: "\(prefix)-soundcheck.csv")
        report["failedChecks"] = benchmark.failures
        let encoded = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try encoded.write(to: URL(fileURLWithPath: "\(prefix).json"), options: .atomic)
        print("Wrote \(prefix).json")
        for failure in benchmark.failures { print("FAIL: \(failure)") }
        if !benchmark.failures.isEmpty { exit(1) }
    }
}

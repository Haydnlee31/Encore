import Foundation

typealias AnalysisMetrics = [String: Any]

func roundedMetric(_ value: Double) -> Double {
    (value * 1_000).rounded() / 1_000
}

func fraction(_ count: Int, _ total: Int) -> Any {
    guard total > 0 else { return NSNull() }
    return roundedMetric(Double(count) / Double(total))
}

func percentile(_ values: [Double], _ percentile: Double) -> Any {
    guard !values.isEmpty else { return NSNull() }
    return roundedMetric(values.sorted()[Int(Double(values.count - 1) * percentile + 0.5)])
}

func errorSummary(_ signed: [Double]) -> AnalysisMetrics {
    let absolute = signed.map(abs)
    let mean: Any = signed.isEmpty ? NSNull() : roundedMetric(signed.reduce(0, +) / Double(signed.count)) as Any
    return ["count": signed.count, "medianAbsoluteMs": percentile(absolute, 0.5),
            "p95AbsoluteMs": percentile(absolute, 0.95), "maxAbsoluteMs": percentile(absolute, 1),
            "signedMedianMs": percentile(signed, 0.5), "signedMeanMs": mean]
}

struct ReferenceHit {
    var time: Double
    var voice: DrumVoice
}

struct ObservedHit {
    var hit: DrumHit
    var emitted: Double
    var packetEnd: Double
}

struct AnalysisRun {
    var frames: [AudioFeatures] = []
    var hits: [ObservedHit] = []
    var baseline: [ObservedHit] = []
    var processing: [Double] = []
    var cpuSeconds: Double = 0
    var duration: Double = 0

    init(samples: [Float], sampleRate: Double, chunks: [Int] = [512]) {
        let analyzer = MusicAnalyzer(sampleRate: sampleRate)
        let hop = Int((sampleRate * 0.005).rounded())
        duration = Double(samples.count) / sampleRate
        frames.reserveCapacity(samples.count / hop)
        var position = 0
        var chunkIndex = 0
        var packetEnds: [Double] = []
        packetEnds.reserveCapacity(samples.count / hop)
        let startCPU = clock()
        while position < samples.count {
            let end = min(position + chunks[chunkIndex % chunks.count], samples.count)
            let chunk = Array(samples[position..<end])
            let start = DispatchTime.now().uptimeNanoseconds
            let output = analyzer.process(chunk)
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            processing.append(Double(elapsed) / 1e6)
            frames.append(contentsOf: output)
            packetEnds.append(contentsOf: repeatElement(Double(end) / sampleRate, count: output.count))
            position = end
            chunkIndex += 1
        }
        cpuSeconds = Double(clock() - startCPU) / Double(CLOCKS_PER_SEC)
        precondition(frames.count == samples.count / hop)
        var previous = AudioFeatures()
        var lastBasic: Double = -1
        for (index, frame) in frames.enumerated() {
            precondition(abs(frame.time - Double((index + 1) * hop) / sampleRate) <= 1e-9)
            precondition(frame.time <= packetEnds[index])
            precondition(frame.phase >= 0 && frame.phase < 1 && frame.bpm.isFinite && frame.rms.isFinite)
            precondition(frame.pitchHz.isFinite && frame.bassHz.isFinite && frame.alternateBPM.isFinite)
            let unitValues = [frame.loudness, frame.flux, frame.high, frame.mid, frame.low, frame.confidence,
                              frame.bass, frame.keys, frame.guitar, frame.vocal, frame.pitchConfidence, frame.tempoAmbiguity]
            precondition(unitValues.allSatisfy { (0...1).contains($0) })
            for hit in frame.hits {
                precondition((0...frame.time).contains(hit.time))
                precondition((0...1).contains(hit.strength) && (0...1).contains(hit.confidence))
                hits.append(ObservedHit(hit: hit, emitted: frame.time, packetEnd: packetEnds[index]))
            }
            if frame.flux >= 0.16, frame.time - lastBasic > 0.08 {
                let rises = [frame.low - previous.low, frame.mid - previous.mid, frame.high - previous.high]
                let voice: DrumVoice = rises[0] == rises.max() ? .kick : (rises[1] >= rises[2] ? .snare : .hat)
                let event = DrumHit(time: max(0, frame.time - 0.008), voice: voice, strength: frame.flux, confidence: 1)
                baseline.append(ObservedHit(hit: event, emitted: frame.time, packetEnd: packetEnds[index]))
                lastBasic = frame.time
            }
            previous = frame
        }
    }

    func rhythm(_ beats: [Double]) -> AnalysisMetrics {
        guard beats.count > 1 else { return [:] }
        var count = 0
        var confident = 0
        var correct = 0
        var doubleErrors = 0
        var halfErrors = 0
        var streak = 0
        var lock: Double?
        var phase: [Double] = []
        var bpmErrors: [Double] = []
        var ambiguities: [Double] = []
        var alternatives = 0
        var correctAlternatives = 0
        var cursor = 0
        for index in 1..<beats.count {
            let beat = beats[index]
            let period = beat - beats[index - 1]
            while cursor + 1 < frames.count && frames[cursor + 1].time <= beat { cursor += 1 }
            let frame = frames[cursor]
            count += 1
            guard frame.confidence >= 0.5, frame.bpm > 0 else { streak = 0; continue }
            confident += 1
            ambiguities.append(Double(frame.tempoAmbiguity))
            if frame.alternateBPM > 0 {
                alternatives += 1
                if abs(frame.alternateBPM * period / 60 - 1) <= 0.04 { correctAlternatives += 1 }
            }
            let ratio = frame.bpm * period / 60
            if abs(ratio - 2) <= 0.08 { doubleErrors += 1 }
            if abs(ratio - 0.5) <= 0.02 { halfErrors += 1 }
            if abs(ratio - 1) <= 0.04 {
                correct += 1
                streak += 1
            } else {
                streak = 0
            }
            if streak >= 3, lock == nil { lock = beats[index - 2] - beats[0] }
            if lock != nil {
                let predicted = frame.phase + (beat - frame.time) * frame.bpm / 60
                phase.append((predicted - predicted.rounded()) * 60_000 / frame.bpm)
                bpmErrors.append(abs(frame.bpm - 60 / period))
            }
        }
        return ["evaluatedBeats": count, "confident": confident, "within4Percent": correct,
                "lockSeconds": lock.map { roundedMetric($0) as Any } ?? NSNull(),
                "halfErrors": halfErrors, "doubleErrors": doubleErrors, "phaseAfterLock": errorSummary(phase),
                "medianAbsoluteBPMErrorAfterLock": percentile(bpmErrors, 0.5),
                "withAlternateBPM": alternatives, "alternateWithin4Percent": correctAlternatives,
                "medianAmbiguity": percentile(ambiguities, 0.5)]
    }

    func activity(from start: Double = 0, until end: Double = .infinity, pitch: Double? = nil) -> AnalysisMetrics {
        let segment = frames.filter { $0.time >= start && $0.time < end }
        let stable = segment.filter { $0.time >= start + 0.18 }
        var result: AnalysisMetrics = [:]
        var means: AnalysisMetrics = [:]
        var active: AnalysisMetrics = [:]
        var delays: AnalysisMetrics = [:]
        var winners: AnalysisMetrics = [:]
        var bandWinners: AnalysisMetrics = [:]
        let roles: [(String, KeyPath<AudioFeatures, Float>)] = [
            ("bass", \.bass), ("guitar", \.guitar), ("vocal", \.vocal), ("keys", \.keys)
        ]
        let bandLeads = stable.map { frame -> String? in
            let scores = [frame.low * 0.72, frame.mid * 0.59, Float.zero, frame.high * 0.37]
            guard let best = scores.max(), best >= 0.35, let index = scores.firstIndex(of: best) else { return nil }
            return roles[index].0
        }
        for (role, key) in roles {
            let levels = stable.map { Double($0[keyPath: key]) }
            means[role] = roundedMetric(levels.reduce(0, +) / Double(max(1, stable.count)))
            active[role] = fraction(levels.filter { $0 >= 0.35 }.count, stable.count)
            let first = segment.first { $0[keyPath: key] >= 0.35 }
            delays[role] = first.map { roundedMetric(1_000 * ($0.time - start)) as Any } ?? NSNull()
            let wins = stable.filter { frame in
                frame[keyPath: key] >= 0.35 && roles.allSatisfy { frame[keyPath: $0.1] <= frame[keyPath: key] }
            }.count
            winners[role] = fraction(wins, stable.count)
            bandWinners[role] = fraction(bandLeads.filter { $0 == role }.count, stable.count)
        }
        if let pitch {
            let accurate = stable.filter { frame in
                frame.pitchHz > 0 && abs(1_200 * log2(Double(frame.pitchHz) / pitch)) <= 50
            }.count
            result["pitchWithin50Cents"] = fraction(accurate, stable.count)
        }
        result["activeFraction"] = active
        result["dominantFraction"] = winners
        result["bandFallbackDominantFraction"] = bandWinners
        result["peakVocal"] = roundedMetric(Double(stable.map(\.vocal).max() ?? 0))
        result["possibleMouthFraction"] = fraction(stable.filter { $0.vocal > 0.51 && $0.guitar < 0.46 }.count, stable.count)
        result["guitarLeadFraction"] = fraction(stable.filter {
            $0.guitar > 0.42 && $0.guitar > max($0.keys, $0.vocal) * 1.22
        }.count, stable.count)
        result["mean"] = means
        result["firstAboveThresholdMs"] = delays
        result["confidentBeatFraction"] = fraction(stable.filter { $0.confidence >= 0.5 }.count, stable.count)
        result["silentFraction"] = fraction(stable.filter(\.isSilent).count, stable.count)
        let drums = hits.filter { $0.hit.time >= start && $0.hit.time < end }
        result["detectedDrums"] = drums.count
        result["byVoice"] = Dictionary(grouping: drums) { $0.hit.voice.rawValue }.mapValues(\.count)
        return result
    }

    func contour(_ notes: [FixturePitch], part: FixturePart) -> AnalysisMetrics {
        var errors: [Double] = []
        var delays: [Double] = []
        var evaluated = 0
        for note in notes {
            var first: Double?
            for frame in frames where frame.time >= note.time && frame.time < note.time + note.duration - 0.05 {
                let age = frame.time - note.time
                let expected = note.frequency * (note.bend ? 1 + 0.091 * min(1, age / 0.35) : 1)
                let measured = Double(part == .bass ? frame.bassHz : frame.pitchHz)
                let cents = measured > 0 ? abs(1_200 * log2(measured / expected)) : .infinity
                if first == nil, cents <= 50 { first = age * 1_000 }
                if age >= 0.18 {
                    evaluated += 1
                    if measured > 0 { errors.append(cents) }
                }
            }
            if let first { delays.append(first) }
        }
        return ["notes": notes.count, "recognized": delays.count, "medianNoteDelayMs": percentile(delays, 0.5),
                "evaluatedFrames": evaluated, "withEstimate": errors.count, "medianErrorCents": percentile(errors, 0.5),
                "within50Cents": fraction(errors.filter { $0 <= 50 }.count, evaluated)]
    }
}

struct DrumScore {
    private var expected = 0
    private var observed = 0
    private var errors: [Double] = []
    private var emissions: [Double] = []
    private var packetEnds: [Double] = []

    mutating func add(_ reference: [ReferenceHit], _ hits: [ObservedHit], voice: DrumVoice) {
        let truth = reference.filter { $0.voice == voice }
        let predictions = hits.filter { $0.hit.voice == voice }
        expected += truth.count
        observed += predictions.count
        var pairs: [(reference: Int, detection: Int, error: Double)] = []
        for (index, event) in truth.enumerated() {
            for (candidate, prediction) in predictions.enumerated() {
                let error = prediction.hit.time - event.time
                if abs(error) <= 0.045 { pairs.append((index, candidate, error)) }
            }
        }
        var usedEvents = Set<Int>()
        var usedHits = Set<Int>()
        for pair in pairs.sorted(by: { abs($0.error) < abs($1.error) }) {
            guard !usedEvents.contains(pair.reference), !usedHits.contains(pair.detection) else { continue }
            usedEvents.insert(pair.reference)
            usedHits.insert(pair.detection)
            errors.append(1_000 * pair.error)
            emissions.append(1_000 * (predictions[pair.detection].emitted - truth[pair.reference].time))
            packetEnds.append(1_000 * (predictions[pair.detection].packetEnd - truth[pair.reference].time))
        }
    }

    var metrics: AnalysisMetrics {
        ["expected": expected, "matched": errors.count, "missed": expected - errors.count,
         "extra": observed - errors.count, "precision": fraction(errors.count, observed),
         "recall": fraction(errors.count, expected), "onset": errorSummary(errors),
         "emittedAfterOnset": errorSummary(emissions), "packetEndAfterOnset": errorSummary(packetEnds)]
    }
}

struct KitScore {
    private var scores: [DrumVoice: DrumScore] = [:]
    private var all = DrumScore()

    mutating func add(_ reference: [ReferenceHit], _ hits: [ObservedHit]) {
        for voice in DrumVoice.allCases {
            scores[voice, default: DrumScore()].add(reference, hits, voice: voice)
            all.add(reference, hits, voice: voice)
        }
    }

    var metrics: AnalysisMetrics {
        var result: AnalysisMetrics = ["all": all.metrics]
        for (voice, score) in scores { result[voice.rawValue] = score.metrics }
        return result
    }
}

struct AnalysisCost {
    var seconds: Double = 0
    var cpu: Double = 0
    var wall: Double = 0
    var milliseconds: [Double] = []

    mutating func add(_ run: AnalysisRun) {
        seconds += run.duration
        cpu += run.cpuSeconds
        wall += run.processing.reduce(0, +) * 0.001
        milliseconds += run.processing
    }

    var metrics: AnalysisMetrics {
        ["pcmSeconds": roundedMetric(seconds), "cpuSecondsIncludingHarness": roundedMetric(cpu),
         "oneCorePercent": roundedMetric(cpu / max(0.001, seconds) * 100),
         "throughputXRealtime": roundedMetric(seconds / max(0.001, wall)), "calls": milliseconds.count,
         "processP50Ms": percentile(milliseconds, 0.50), "processP95Ms": percentile(milliseconds, 0.95),
         "processP99Ms": percentile(milliseconds, 0.99)]
    }
}

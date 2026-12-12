import AVFoundation
import CryptoKit
import Foundation

struct SoundcheckReference: Decodable {
    struct Event: Decodable {
        let instrument: String
        let articulation: String
        let time: Double
    }

    let events: [Event]
    let beats: [Double]
    let sampleRate: Int
    let totalFrames: Int

    var hits: [ReferenceHit] {
        events.compactMap { event in
            if event.instrument == "tom" {
                return ReferenceHit(time: event.time, voice: event.articulation == "high" ? .tomHigh : .tomLow)
            }
            guard let voice = DrumVoice(rawValue: event.instrument) else { return nil }
            return ReferenceHit(time: event.time, voice: voice)
        }
    }
}

func readMono(_ path: String) throws -> (samples: [Float], sampleRate: Double) {
    let audio = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let format = audio.processingFormat
    let capacity = AVAudioFrameCount(audio.length)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    try audio.read(into: buffer)
    guard let channels = buffer.floatChannelData else { throw CocoaError(.fileReadCorruptFile) }
    var samples = [Float](repeating: 0, count: Int(buffer.frameLength))
    for channel in 0..<Int(format.channelCount) {
        for index in samples.indices { samples[index] += channels[channel][index] / Float(format.channelCount) }
    }
    return (samples, format.sampleRate)
}

func checkSoundcheck(mix: String, reference: String, trace: String) throws -> AnalysisMetrics {
    let manager = FileManager.default
    guard manager.fileExists(atPath: mix) else { return ["status": "mix unavailable"] }
    let (samples, sampleRate) = try readMono(mix)
    let run = AnalysisRun(samples: samples, sampleRate: sampleRate)
    let audioData = try Data(contentsOf: URL(fileURLWithPath: mix), options: .mappedIfSafe)
    let hash = SHA256.hash(data: audioData).map { String(format: "%02x", $0) }.joined()
    var cost = AnalysisCost()
    cost.add(run)
    var result: AnalysisMetrics = ["status": "unlabeled mix", "duration": run.duration,
                                   "sampleRate": sampleRate, "sha256": hash, "activity": run.activity(),
                                   "performance": cost.metrics]
    if let first = run.frames.first(where: { !$0.isSilent }), let last = run.frames.last(where: { !$0.isSilent }) {
        result["firstAudibleFrameSeconds"] = roundedMetric(first.time)
        result["lastAudibleFrameSeconds"] = roundedMetric(last.time)
    }
    var events = [ReferenceHit]()
    if manager.fileExists(atPath: "\(reference)/events.json"),
       manager.contentsEqual(atPath: mix, andPath: "\(reference)/Soundcheck.wav") {
        let data = try Data(contentsOf: URL(fileURLWithPath: "\(reference)/events.json"))
        let truth = try JSONDecoder().decode(SoundcheckReference.self, from: data)
        precondition(truth.sampleRate == Int(sampleRate) && truth.totalFrames == samples.count)
        var score = KitScore()
        var baseline = KitScore()
        events = truth.hits
        score.add(events, run.hits)
        baseline.add(events, run.baseline)
        result["status"] = "matching generated mix and event log"
        result["rhythm"] = run.rhythm(truth.beats)
        result["drums"] = score.metrics
        result["baseline"] = baseline.metrics
        var stems: AnalysisMetrics = [:]
        for part in ["drums", "bass", "guitar", "keys"] {
            let path = "\(reference)/\(part).wav"
            guard manager.fileExists(atPath: path) else { continue }
            let stem = try readMono(path)
            guard stem.sampleRate == sampleRate, stem.samples.count == samples.count else { continue }
            let isolated = AnalysisRun(samples: stem.samples, sampleRate: sampleRate)
            let muted = AnalysisRun(samples: zip(samples, stem.samples).map(-), sampleRate: sampleRate)
            stems["isolated_\(part)"] = isolated.activity()
            stems["muted_\(part)"] = muted.activity()
            if part == "drums" {
                var isolatedKit = KitScore()
                isolatedKit.add(events, isolated.hits)
                result["isolatedDrums"] = isolatedKit.metrics
                result["rhythmWithoutDrums"] = muted.rhythm(truth.beats)
            }
        }
        result["stems"] = stems
    }
    var csv = "endSeconds,bpm,phase,confidence,rms,bass,guitar,vocal,keys,pitchHz,detected,reference\n"
    var prior: Double = -1
    for frame in run.frames where !frame.hits.isEmpty || frame.time - prior >= 0.05 {
        let values = [frame.time, frame.bpm, frame.phase, Double(frame.confidence), Double(frame.rms),
                      Double(frame.bass), Double(frame.guitar), Double(frame.vocal), Double(frame.keys), Double(frame.pitchHz)]
        let detections = frame.hits.map { "\($0.voice.rawValue)@\(roundedMetric($0.time))" }
        let expected = events.filter { $0.time > prior && $0.time <= frame.time }
            .map { "\($0.voice.rawValue)@\(roundedMetric($0.time))" }
        csv += values.map { String(roundedMetric($0)) }.joined(separator: ",")
        csv += ",\(detections.joined(separator: ";")),\(expected.joined(separator: ";"))\n"
        prior = frame.time
    }
    try csv.write(toFile: trace, atomically: true, encoding: .utf8)
    return result
}

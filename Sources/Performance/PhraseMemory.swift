import Foundation
import simd

struct PhraseMemory {
    struct Match { let count: Int; let motif: Float }
    private struct Print {
        var timbre = SIMD8<Float>(repeating: 0)
        var rhythm = SIMD8<Float>(repeating: 0)
        var harmony = SIMD16<Float>(repeating: 0)

        mutating func listen(_ frame: AudioFeatures) {
            timbre += SIMD8(frame.low,frame.mid,frame.high,frame.bass,frame.keys,frame.guitar,frame.vocal,frame.flux)
            let index = min(3,max(0,Int(frame.phase * 4)))
            rhythm[index] += frame.flux
            for hit in frame.hits { rhythm[4 + index] += hit.strength * (hit.voice == .kick ? 2 : 1) }
            if frame.pitchConfidence > 0.38 && frame.pitchHz > 30 {
                let note = Int((12 * log2(frame.pitchHz / 440)).rounded())
                harmony[(note % 12 + 12) % 12] += frame.pitchConfidence
            }
        }

        mutating func normalize() {
            timbre /= max(0.001,(timbre * timbre).sum().squareRoot())
            rhythm /= max(0.001,(rhythm * rhythm).sum().squareRoot())
            harmony /= max(0.001,(harmony * harmony).sum().squareRoot())
        }

        func distance(to other: Print) -> Float {
            let tone = timbre - other.timbre
            let pattern = rhythm - other.rhythm
            let melody = harmony - other.harmony
            return (tone * tone).sum() * 0.43 + (pattern * pattern).sum() * 0.27 + (melody * melody).sum() * 0.3
        }
    }

    private struct Section {
        let beats: [Print]
        let motif: Float
        var returns = 0
        var last: Int
    }
    private var current = Print()
    private var beats: [Print] = []
    private var sections: [Section] = []
    private var counter = 0
    private var lastBeat = -1.0

    mutating func observe(_ frame: AudioFeatures, beat: Bool) -> Match? {
        guard !frame.isSilent, frame.bpm > 0, frame.confidence > 0.38 else { return nil }
        defer { current.listen(frame) }
        guard beat else { return nil }
        defer { lastBeat = frame.time }
        if lastBeat < 0 || frame.time - lastBeat > 1.6 {
            current = Print()
            beats.removeAll(keepingCapacity: true)
            return nil
        }
        current.normalize()
        beats.append(current)
        current = Print()
        guard beats.count == 8 else { return nil }
        defer { beats.removeAll(keepingCapacity: true); counter += 1 }
        var best: Int?
        var threshold: Float = 0.128
        for (index,section) in sections.enumerated() where counter - section.last >= 2 {
            var distance: Float = 0
            for offset in beats.indices { distance += beats[offset].distance(to: section.beats[offset]) }
            if distance / 8 < threshold { threshold = distance / 8; best = index }
        }
        if let best {
            sections[best].last = counter
            sections[best].returns += 1
            return Match(count: sections[best].returns,motif: sections[best].motif)
        }
        if sections.count == 24 { sections.removeFirst() }
        let motif = noise(counter + 74)
        sections.append(Section(beats: beats,motif: motif,last: counter))
        return Match(count: 0,motif: motif)
    }
}

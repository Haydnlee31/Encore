import Foundation

private struct HarmonicLine {
    var pitch: Float = 0
    var root: Float = 0
    var energy: Float = 0
    var strength: Float = 0
    var brightness: Float = 0
    var vowel: Float = 0
    var formantGap: Float = 0
    var partials = 0

    init() {}

    init(pitch: Float, fundamental: Float, spectrum: AnalysisSpectrum, floor: Float) {
        self.pitch = pitch
        root = fundamental
        let bins = spectrum.magnitude
        var power = fundamental * fundamental
        var bright: Float = 0
        var valley = fundamental
        var lower = fundamental
        var summed = fundamental
        var gapPower: Float = 0
        var gapCount: Float = 0
        let end = min(18, Int(min(5_000, Float(bins.count - 3) * spectrum.binHz) / pitch))
        if end >= 2 {
            for harmonic in 2...end {
                let frequency = pitch * Float(harmonic)
                let center = Int((frequency / spectrum.binHz).rounded())
                let value = max(bins[center - 1], bins[center], bins[center + 1])
                if (1_000...1_650).contains(frequency) {
                    gapPower += value * value
                    gapCount += 1
                }
                let shoulder = max(bins[center - 2], bins[center + 2])
                guard value > max(floor, fundamental * 0.035), value > shoulder else {
                    if frequency > 620 { valley = 0 }
                    continue
                }
                partials += 1
                power += value * value
                summed += min(fundamental, value) / sqrtf(Float(harmonic))
                if harmonic >= 4 { bright += value * value }
                if frequency < 1_050 { lower = max(lower, value) }
                if frequency > 1_150, frequency < 3_500 {
                    let contrast = (value - 1.65 * valley) / lower
                    vowel = max(vowel, analysisUnit(contrast * 3.8))
                }
                if frequency > 620 { valley = min(valley, value) }
            }
        }
        energy = sqrtf(power)
        strength = summed
        brightness = sqrtf(bright / max(1e-12, power))
        if gapCount >= 2 { formantGap = analysisUnit((0.18 - sqrtf(gapPower / gapCount) / root) * 14) }
    }
}

private struct PitchContinuity {
    var pitch: Float = 0
    var duration: Float = 0
    var drift: Float = 0
    var vowel: Float = 0
    var modulation: Float = 0
    private var direction: Float = 0
    private var turnPitch: Float = 0
    private var turnTime: Float = 0

    mutating func track(_ frequency: Float, interval: Float) {
        if frequency > 0, pitch > 0, abs(frequency - pitch) < pitch * 0.05 {
            duration += interval
            drift += 0.22 * (abs(frequency - pitch) / pitch - drift)
            let delta = (frequency - pitch) / pitch
            if abs(delta) > 0.001 {
                if delta * direction < 0 {
                    let excursion = abs(pitch - turnPitch) / pitch
                    let halfCycle = duration - turnTime
                    if (0.055...0.15).contains(halfCycle), (0.014...0.05).contains(excursion) {
                        modulation = min(1, modulation + 0.56)
                    } else {
                        modulation *= 0.25
                    }
                    turnPitch = pitch
                    turnTime = duration
                }
                direction = delta
            }
            if duration - turnTime > 0.16 { modulation = 0 }
        } else {
            duration = 0
            drift = 0
            vowel = 0
            modulation = 0
            direction = 0
            turnPitch = frequency
            turnTime = 0
        }
        pitch = frequency
    }
}

struct TonalEvidence {
    private var lines: [PitchContinuity] = []
    private var bottom = PitchContinuity()
    private var lastDrum: Double = -1
    private var lastSnare: Double = -1
    private var bass: Float = 0
    private var guitar: Float = 0
    private var keys: Float = 0
    private var vocal: Float = 0
    private var pitch: Float = 0
    private var bassPitch: Float = 0
    private var previousLowEnergy: Float = 0
    private var pitchConfidence: Float = 0
    private var harmonicLayers: Float = 0

    private func envelope(_ previous: Float, _ target: Float) -> Float {
        previous + (target - previous) * (target > previous ? 0.43 : 0.21)
    }

    mutating func update(_ spectrum: AnalysisSpectrum, time: Double, interval: Float) {
        let bins = spectrum.magnitude
        let limit = min(Int(5_000 / spectrum.binHz), bins.count - 1)
        var power: Float = 0
        for index in 1..<limit { power += bins[index] * bins[index] }
        let level = sqrtf(power)
        let floor = max(0.00025, level * 0.027)
        var bassLine = HarmonicLine()
        var candidates: [HarmonicLine] = []
        let end = min(Int(1_150 / spectrum.binHz), bins.count - 2)
        for index in 2...end {
            let amplitude = bins[index]
            guard amplitude > max(floor, level * 0.087),
                  amplitude > bins[index - 1], amplitude >= bins[index + 1] else { continue }
            let offset = analysisPeakOffset(bins[index - 1], amplitude, bins[index + 1])
            let frequency = (Float(index) + offset) * spectrum.binHz
            guard frequency > 32 else { continue }
            let note = HarmonicLine(pitch: frequency, fundamental: amplitude, spectrum: spectrum, floor: floor)
            if frequency < 132 {
                if note.strength > bassLine.strength { bassLine = note }
                continue
            }
            if bassLine.pitch > 0, frequency < 8.5 * bassLine.pitch,
               abs(frequency - (frequency / bassLine.pitch).rounded() * bassLine.pitch) < spectrum.binHz,
               amplitude < bassLine.energy * 0.45 { continue }
            if candidates.contains(where: { lower in
                let harmonic = (frequency / lower.pitch).rounded()
                return harmonic >= 2 && abs(frequency - harmonic * lower.pitch) < spectrum.binHz &&
                    amplitude < lower.energy * 0.90
            }) { continue }
            candidates.append(note)
        }

        let denominator = max(0.0015, level)
        let lowMix = analysisUnit(bassLine.energy / denominator * 1.55)
        bottom.track(bassLine.pitch, interval: interval)
        let lowSustain = analysisUnit((bottom.duration - 0.036) * 16)
        let falling = bassLine.energy < previousLowEnergy * 0.86
        let lowGate: Float = time - lastDrum < 0.070 || falling ? 0 : 1
        previousLowEnergy = bassLine.energy
        bass = envelope(bass, lowMix * lowSustain * lowGate)
        bassPitch = lowSustain > 0.25 && lowGate > 0 && lowMix > 0.28 ? bottom.pitch : 0

        candidates.sort { $0.strength > $1.strength }
        var next: [PitchContinuity] = []
        var singing: Float = 0
        var strings: Float = 0
        var piano: Float = 0
        var strongest: Float = 0
        var sustainedLines = lowSustain * lowGate * analysisUnit(lowMix * 2)
        for note in candidates.prefix(5) {
            let closest = lines.min { abs($0.pitch - note.pitch) < abs($1.pitch - note.pitch) }
            var track = closest ?? PitchContinuity()
            track.track(note.pitch, interval: interval)
            let maturity = analysisUnit((track.duration - 0.022) * 19)
            let clarity = min(note.energy, note.root * 1.60) / denominator
            let sustained = maturity * analysisUnit((clarity - 0.11) * 2.15)
            let wireGate: Float = note.pitch < 260 && time - lastSnare < 0.105 ? 0.25 : 1
            let activity = wireGate * sustained
            sustainedLines += analysisUnit((track.duration - 0.113) * 9) * analysisUnit((clarity - 0.115) * 8)
            let motion = analysisUnit((track.drift - 0.0012) * 375)
            let vowelRange = (135...570).contains(note.pitch) && note.partials >= 5 && track.drift < 0.016
            let exposed = analysisUnit((clarity - 0.48) * 4) * analysisUnit(Float(note.partials - 5) / 3)
            let modulation = exposed * track.modulation * note.formantGap
            let shape = analysisUnit((0.68 + modulation * 0.11 - note.brightness) * 7)
            let contrast = analysisUnit(note.vowel * (1 + modulation)) * analysisUnit(Float(note.partials - 3) / 3)
            let evidence = vowelRange ? shape * contrast * motion * analysisUnit((clarity - 0.23) * 4.2) : 0
            let rise = 0.16 + 0.12 * modulation
            track.vowel += (evidence - track.vowel) * (evidence > track.vowel ? rise : 0.30)
            let voice = analysisUnit((track.vowel - 0.42) * 3.35) * analysisUnit((track.duration - 0.21) * 10)
            let bright = analysisUnit((note.brightness - 0.07) * 4.8)
            let rich = analysisUnit(Float(note.partials - 2) / 4)
            let picked = analysisUnit(0.75 * bright + 0.32 * rich + motion * 0.21)
            let instrumental = activity * (1 - max(voice, track.vowel * 0.82))
            singing = max(singing, voice)
            strings = max(strings, instrumental * picked)
            piano = max(piano, instrumental * (1 - picked))
            if activity > 0.24 && note.strength > strongest {
                pitch = note.pitch
                pitchConfidence = min(activity, analysisUnit(clarity * 1.47))
                strongest = note.strength
            }
            next.append(track)
        }
        lines = next
        harmonicLayers = envelope(harmonicLayers,sustainedLines)
        vocal = envelope(vocal, singing)
        guitar = envelope(guitar, strings)
        keys = envelope(keys, piano)
        if strongest == 0 {
            pitch = bassPitch
            pitchConfidence = pitch > 0 ? lowMix * lowSustain : 0
        }
    }

    mutating func apply(to frame: inout AudioFeatures) {
        if frame.hits.contains(where: { $0.voice == .snare }) { lastSnare = frame.time }
        if frame.hits.contains(where: { $0.voice == .kick || $0.voice == .tomLow || $0.voice == .tomHigh }) {
            lastDrum = frame.time
        }
        frame.bass = bass
        frame.guitar = guitar
        frame.keys = keys
        frame.vocal = vocal
        frame.pitchHz = pitch
        frame.bassHz = bassPitch
        frame.pitchConfidence = pitchConfidence
        frame.harmonicLayers = harmonicLayers
    }
}

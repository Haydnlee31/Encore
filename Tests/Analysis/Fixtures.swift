import Foundation

struct FixtureNoise {
    var state: UInt64

    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var bits = state
        bits = (bits ^ (bits >> 30)) &* 0xBF58476D1CE4E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D049BB133111EB
        bits ^= bits >> 31
        return Double(bits >> 11) / 4_503_599_627_370_496 - 1
    }
}

enum FixturePart: String, CaseIterable {
    case bass, guitar, keys, vocal

    var frequency: Double {
        switch self {
        case .bass: return 73.42
        case .guitar: return 329.63
        case .keys: return 261.63
        case .vocal: return 196
        }
    }
}

struct FixturePitch {
    var time: Double
    var duration: Double
    var frequency: Double
    var bend: Bool
}

struct FixtureMix {
    let rate: Double
    var pcm: [Float]
    var hits: [ReferenceHit] = []
    var beats: [Double] = []
    var noise: FixtureNoise

    init(rate: Double, seconds: Double, seed: UInt64) {
        self.rate = rate
        pcm = .init(repeating: 0, count: Int((seconds * rate).rounded()))
        noise = FixtureNoise(state: seed)
    }

    mutating func drum(_ voice: DrumVoice, at onset: Double, gain: Double = 1) {
        let start = Int((onset * rate).rounded())
        guard pcm.indices.contains(start) else { return }
        hits.append(ReferenceHit(time: Double(start) / rate, voice: voice))
        let frequency = 1 + 0.065 * noise.next()
        let length = 1 + 0.2 * noise.next()
        let velocity = gain * (0.88 + 0.12 * noise.next())
        let end = min(pcm.count, start + Int(rate * (voice == .crash ? 1.8 : 0.58)))
        let cycle = 2 * Double.pi * frequency
        var previous: Double = 0
        var filtered: Double = 0
        for index in start..<end {
            let time = Double(index - start) / rate
            let age = time / length
            let white = noise.next()
            let bright = white - previous
            previous = white
            filtered += (white - filtered) * 0.48
            let value: Double
            switch voice {
            case .kick:
                let body = sin(cycle * (51 * time + 1.66 * (1 - exp(-age / 0.011))))
                let click = 0.18 * white * exp(-age / 0.0022)
                value = 0.86 * body * exp(-age / 0.071) + click
            case .snare:
                let body = sin(cycle * (189 * time + 0.55 * (1 - exp(-age / 0.008))))
                let wires = 0.67 * filtered + 0.16 * white - 0.07 * bright
                value = 0.32 * body * exp(-age / 0.039) + wires * exp(-age / 0.072)
            case .tomLow, .tomHigh:
                let pitch: Double = voice == .tomLow ? 112 : 173
                let phase = cycle * (time * pitch + 0.86 * (1 - exp(-age / 0.018)))
                let body = 0.58 * sin(phase) + 0.15 * sin(phase * 1.63)
                value = body * exp(-age / 0.116) + 0.09 * white * exp(-age / 0.004)
            case .hat, .openHat, .crash:
                let decay: Double = voice == .hat ? 0.014 : (voice == .openHat ? 0.066 : 0.28)
                let ring = sin(cycle * 6_901 * time) * sin(cycle * 1_129 * time)
                let metal = 0.62 * bright + 0.23 * ring + (voice == .crash ? 0.24 * white : 0)
                value = (voice == .crash ? 0.26 : 0.17) * metal * exp(-age / decay)
            }
            pcm[index] += Float(value * velocity)
        }
    }

    mutating func note(_ part: FixturePart, at onset: Double, duration: Double, frequency: Double,
                       gain: Double, bend: Bool = false) {
        let start = max(0, Int((onset * rate).rounded()))
        let end = min(pcm.count, start + Int(duration * rate))
        guard end > start else { return }
        let cycle = 2 * Double.pi
        let color = 1 + 0.08 * noise.next()
        let vibrato = 5.1 + noise.next()
        var harmonics: [Double] = []
        for index in 1...min(20, Int(0.45 * rate / frequency)) {
            let harmonic = Double(index)
            let weight: Double
            switch part {
            case .bass: weight = index <= 5 ? pow(0.4, harmonic - 1) : 0
            case .keys: weight = index <= 6 ? pow(0.30 * color, harmonic - 1) : 0
            case .guitar: weight = pow(harmonic, -1.13 * color) * (index % 4 == 0 ? 0.54 : 1)
            case .vocal:
                let center = frequency * harmonic
                let first = exp(-pow((center - 645 * color) / 205, 2))
                let second = exp(-pow((center - 1_930 * color) / 230, 2))
                let third = exp(-pow((center - 2_820 * color) / 286, 2))
                weight = (1 / harmonic + first + second * 0.73 + third * 0.26) / sqrt(harmonic)
            }
            harmonics.append(weight)
        }
        var phase: Double = 0
        for index in start..<end {
            let time = Double(index - start) / rate
            let vibratoDepth: Double = part == .vocal ? 0.014 : (part == .guitar ? 0.007 : 0)
            let slide = bend ? 0.091 * min(1, time / 0.35) : 0
            phase += cycle * frequency * (1 + slide + vibratoDepth * sin(cycle * vibrato * time)) / rate
            var value: Double = 0
            for (offset, coefficient) in harmonics.enumerated() where coefficient > 0 {
                let partial = Double(offset + 1)
                let stretched = part == .keys ? partial * (1 + 0.00009 * partial * partial) : partial
                value += coefficient * sin(stretched * phase)
            }
            let attack = min(1, time / (part == .vocal ? 0.067 : 0.007))
            let release = min(1, (duration - time) / 0.041)
            let sustain = part == .vocal ? 1 : exp(-time * 0.78)
            pcm[index] += Float(value * attack * sustain * release * gain)
        }
    }

    mutating func normalize(to rms: Float) {
        let power = pcm.reduce(0.0) { $0 + Double($1) * Double($1) }
        let scaling = rms / max(1e-6, Float(sqrt(power / Double(pcm.count))))
        for index in pcm.indices { pcm[index] *= scaling }
    }

    mutating func mixRoom() {
        let delay = Int(rate * (0.017 + noise.next() * 0.004))
        let gain = Float(0.78 + noise.next() * 0.28)
        for index in pcm.indices {
            let reflection: Float = index >= delay ? 0.095 * pcm[index - delay] : 0
            pcm[index] = tanhf(gain * (pcm[index] + reflection)) + Float(noise.next()) * 0.00018
        }
    }
}

struct AnalysisFixtures {
    let seed: UInt64
    let variation: Bool
    var transpose: Double = 1

    func groove(_ scenario: String, tempo: Double, rate: Double) -> FixtureMix {
        var mix = FixtureMix(rate: rate, seconds: 22, seed: seed &+ UInt64(tempo * 51))
        var time = 0.27 + 0.16 * mix.noise.next()
        var index = 0
        while time < 21.35 {
            var current = tempo
            if scenario == "drift" { current += time * 1.48 }
            if scenario == "change", time >= 10 { current = 151 }
            let duration = 60 / current
            mix.beats.append(time)
            let meter = scenario == "meter" && index >= 16 ? 3 : 4
            let step = (meter == 3 ? index - 16 : index) % meter
            let jitter = mix.noise.next() * (variation ? 0.006 : 0.002)
            let downbeat = step == 0
            let kick = step == 0 || (meter == 4 && step == 2)
            let syncopated = scenario == "offbeats" && step == 2 && index % 8 == 2
            if !syncopated {
                mix.drum(kick ? .kick : .snare, at: time + jitter, gain: downbeat ? 1 : 0.83)
            }
            if scenario == "offbeats" && index % 4 == 1 {
                mix.drum(.kick, at: time + duration * 0.75, gain: 0.68)
            }
            if variation {
                if index % 9 == 1 { mix.drum(.snare, at: time + duration * 0.25, gain: 0.32) }
                if index % 7 == 4 { mix.drum(.kick, at: time + duration * 0.75, gain: 0.63) }
                if index % 3 == 0 { mix.drum(.hat, at: time + 0.003, gain: 0.58) }
            }
            let after = duration * (scenario == "swing" ? 2 / 3 : 0.5)
            mix.drum(index % 8 == 7 ? .openHat : .hat, at: time + after + jitter, gain: 0.76)
            if index % 16 == 0 { mix.drum(.crash, at: time, gain: 0.76) }
            let root = [55.0, 65.41, 73.42, 49.0][(index / 4) % 4] * (variation ? 1.122 : 1) * transpose
            if kick {
                mix.note(.bass, at: time + 0.014, duration: duration * 1.57, frequency: root, gain: 0.135)
            }
            if index % 2 == 1 {
                mix.note(.guitar, at: time + 0.011, duration: duration * 1.24, frequency: root * 6, gain: 0.064)
            }
            if downbeat {
                for ratio in [4.0, 5, 6] {
                    mix.note(.keys, at: time + 0.024, duration: duration * 2.8, frequency: root * ratio, gain: 0.041)
                }
            }
            index += 1
            time += duration
        }
        mix.mixRoom()
        return mix
    }

    func challenge(_ scenario: String) -> FixtureMix {
        var mix = FixtureMix(rate: variation ? 44_100 : 48_000, seconds: 13, seed: seed ^ 0xFEED)
        var time = 0.36
        var index = 0
        while time < 11.7 {
            let onset = time + mix.noise.next() * 0.004
            switch scenario {
            case "roll":
                mix.drum(.snare, at: onset, gain: index % 4 == 0 ? 1 : 0.59)
                time += variation ? 0.071 + mix.noise.next() * 0.011 : 0.083
            case "flams":
                mix.drum(.snare, at: onset, gain: 0.49)
                mix.drum(.snare, at: onset + (variation ? 0.028 : 0.035) + mix.noise.next() * 0.012)
                time += 0.39
            case "doubleKick":
                mix.drum(.kick, at: onset)
                mix.drum(.kick, at: onset + (variation ? 0.074 : 0.088) + mix.noise.next() * 0.023, gain: 0.75)
                time += 0.42
            case "toms":
                mix.drum(index.isMultiple(of: 2) ? .tomLow : .tomHigh, at: onset)
                time += variation ? 0.14 + mix.noise.next() * 0.038 : 0.16
            case "stops":
                mix.drum(index % 4 == 3 ? .snare : .kick, at: onset)
                mix.drum(index % 8 == 0 ? .crash : .hat, at: onset)
                let pause = variation ? mix.noise.next() > 0.63 : index % 9 == 8
                time += pause ? 1.5 : 0.3
            case "kickOnly":
                mix.drum(.kick, at: onset)
                time += 0.5
            case "sineBursts":
                let start = Int((onset * mix.rate).rounded())
                let frequency = (variation ? 42.0 : 55.0) * transpose
                mix.hits.append(ReferenceHit(time: Double(start) / mix.rate, voice: .kick))
                for sample in start..<(start + Int(0.45 * mix.rate)) {
                    let age = Double(sample - start) / mix.rate
                    mix.pcm[sample] = Float(0.29 * exp(-age / 0.075) * sin(2 * .pi * frequency * age))
                }
                time += 0.5
            default:
                let voices = DrumVoice.allCases
                mix.drum(voices[index % voices.count], at: onset)
                time += 0.25 + mix.noise.next() * 0.09
            }
            index += 1
        }
        if scenario != "stops" && scenario != "sineBursts" { mix.mixRoom() }
        return mix
    }

    func maskedFill() -> FixtureMix {
        var mix = FixtureMix(rate: variation ? 48_000 : 44_100, seconds: 18, seed: seed ^ 0x11FA)
        let quarter = 60 / (variation ? 142.0 : 125.0)
        let fill: [DrumVoice] = [.snare, .tomHigh, .tomHigh, .tomLow, .snare, .tomHigh, .tomLow, .tomLow]
        var time = 0.33
        var index = 0
        while time < 16.7 {
            let root = [55.0, 65.41, 49, 73.42][(index / 4) % 4] * transpose
            mix.beats.append(time)
            mix.note(.bass, at: time, duration: quarter * 0.94, frequency: root, gain: 0.24)
            mix.note(.guitar, at: time + 0.006, duration: quarter, frequency: root * 4, gain: 0.20, bend: index % 3 == 2)
            mix.note(.keys, at: time + 0.025, duration: quarter * 1.7, frequency: root * 6, gain: 0.10)
            if index.isMultiple(of: 4) { mix.drum(.crash, at: time, gain: 0.9) }
            if index.isMultiple(of: 2) { mix.drum(.kick, at: time, gain: 0.79) }
            if index % 4 < 2 {
                if !index.isMultiple(of: 2) { mix.drum(.snare, at: time) }
                mix.drum(.hat, at: time + quarter * 0.5)
            } else {
                for step in 0..<4 {
                    let position = (index % 2) * 4 + step
                    let onset = time + quarter * Double(step) * 0.25 + mix.noise.next() * 0.007
                    let velocity = 0.67 + mix.noise.next() * 0.20
                    mix.drum(fill[position], at: onset, gain: velocity)
                }
            }
            index += 1
            time += quarter
        }
        mix.mixRoom()
        return mix
    }

    func control(_ scenario: String) -> FixtureMix {
        var mix = FixtureMix(rate: 44_100, seconds: 9, seed: seed)
        if scenario == "freePiano" || scenario == "pianoPulse" {
            var time = 0.12
            while time < 8.5 {
                let frequency = 320 + 143 * mix.noise.next()
                let steady = scenario == "pianoPulse"
                if steady { mix.beats.append(time) }
                mix.note(.keys, at: time, duration: steady ? 0.48 : 1.7, frequency: frequency, gain: 0.086)
                time += steady ? 0.5 : 0.61 + mix.noise.next() * 0.49
            }
        } else if scenario == "speech" {
            var start = 0.2
            while start < 8.2 {
                let duration = 0.15 + 0.097 * mix.noise.next()
                let frequency = 158 + 42 * mix.noise.next()
                mix.note(.vocal, at: start, duration: duration, frequency: frequency, gain: 0.15, bend: true)
                start += duration + 0.077 + mix.noise.next() * 0.07
            }
        } else if scenario != "silence" {
            for index in mix.pcm.indices {
                let time = Double(index) / mix.rate
                if scenario == "noise" {
                    mix.pcm[index] = Float(mix.noise.next()) * 0.075
                } else {
                    let fade = scenario == "abruptSub" ? 1 : min(1, time * 9) * min(1, (9 - time) * 9)
                    let wave = sin(2 * .pi * time * (variation ? 37 : 48) * transpose)
                    mix.pcm[index] = Float(0.29 * fade * wave)
                }
            }
        }
        return mix
    }

    func parts(_ parts: [FixturePart], bend: Bool = false) -> (mix: FixtureMix, pitch: Double) {
        var mix = FixtureMix(rate: 48_000, seconds: 2.8, seed: seed)
        let shift = (variation ? 1.118 : 1.0) * transpose
        for part in parts {
            let gain = part == .vocal ? 0.078 : 0.13
            mix.note(part, at: 0, duration: 2.8, frequency: part.frequency * shift, gain: gain, bend: bend)
        }
        mix.normalize(to: 0.092)
        return (mix, parts[0].frequency * shift)
    }

    func melody(_ part: FixturePart) -> (mix: FixtureMix, notes: [FixturePitch]) {
        var mix = FixtureMix(rate: variation ? 44_100 : 48_000, seconds: 6.4, seed: seed)
        var notes: [FixturePitch] = []
        let intervals = variation ? [4, -4, 5, 0, -7, 2, -2, 3] : [0, 3, 5, -5, 0, 7, -2, 2]
        for (index, semitones) in intervals.enumerated() {
            let frequency = part.frequency * exp2(Double(semitones) / 12) * transpose
            let bend = part == .guitar && index % 3 == 1
            let time = 0.12 + 0.76 * Double(index)
            let note = FixturePitch(time: time, duration: 0.74, frequency: frequency, bend: bend)
            notes.append(note)
            mix.note(part, at: time, duration: note.duration, frequency: frequency, gain: 0.12, bend: bend)
        }
        return (mix, notes)
    }

    func drumMute() -> FixtureMix {
        var mix = FixtureMix(rate: 48_000, seconds: 16, seed: seed)
        for index in mix.pcm.indices {
            let phase = 2 * Double.pi * 220 * Double(index) / mix.rate
            mix.pcm[index] = Float(0.063 * sin(phase) + 0.014 * sin(phase * 2))
        }
        for index in 0..<32 {
            let time = 0.12 + Double(index) * 0.5
            mix.beats.append(time)
            if !(12..<22).contains(index) {
                mix.drum(index.isMultiple(of: 2) ? .kick : .snare, at: time)
                mix.drum(.hat, at: time + 0.25, gain: 0.69)
            }
        }
        return mix
    }
}

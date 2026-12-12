import Foundation

private struct DrumAttack {
    let onset: Double
    let before: AttackSpectrum
    var peak: AttackSpectrum
    var crest: Float
    var earlyPitch: Float
    var bottomPeak: Float
    var subPeak: Float
    var bodyPeak: Float
    var snapPeak: Float
    var airPeak: Float
    var earlyMetal: Float

    init(time: Double, before: AttackSpectrum, frame: AttackSpectrum) {
        onset = max(0, time)
        self.before = before
        peak = frame
        crest = frame.crest
        earlyPitch = frame.lowPeak
        bottomPeak = frame.bottom
        subPeak = frame.sub
        bodyPeak = frame.drumBody
        snapPeak = frame.snap
        airPeak = frame.air
        earlyMetal = frame.shimmer / max(0.0001, frame.air)
    }

    mutating func measure(_ spectrum: AttackSpectrum) {
        crest = max(crest, spectrum.crest)
        bottomPeak = max(bottomPeak, spectrum.bottom)
        subPeak = max(subPeak, spectrum.sub)
        bodyPeak = max(bodyPeak, spectrum.drumBody)
        snapPeak = max(snapPeak, spectrum.snap)
        airPeak = max(airPeak, spectrum.air)
    }

    func hit(_ voice: DrumVoice, _ level: Float, _ reference: Float, _ certainty: Float) -> DrumHit {
        DrumHit(time: onset, voice: voice, strength: analysisUnit(sqrtf(level / reference)),
                confidence: analysisUnit(certainty))
    }
}

struct PercussionDetector {
    private let delay: Double
    private var previous = AttackSpectrum()
    private var prior = AttackSpectrum()
    private var baseline = AttackSpectrum()
    private var low: DrumAttack?
    private var mid: DrumAttack?
    private var high: DrumAttack?
    private var lastSnare: Double = -1
    private var lastLow: Double = -1
    private var lastHigh: Double = -1
    private var airPeak: Float = 0.01
    private var snapPeak: Float = 0.01
    private var lowPeak: Float = 0.03

    init(window: Double) {
        delay = window * 0.31
    }

    mutating func process(_ spectrum: AttackSpectrum, at time: Double, reference: Float) -> [DrumHit] {
        let onset = time - delay
        let floor = 0.0006 + reference * 0.012
        let bottom = spectrum.bottom
        let snap = spectrum.snap
        let air = spectrum.air
        var hits: [DrumHit] = []

        lowPeak = max(0.012, lowPeak * 0.998, bottom)
        snapPeak = max(0.005, snapPeak * 0.998, snap)
        airPeak = max(0.005, airPeak * 0.998, air)
        let bodyJump = spectrum.drumBody > 1.65 * prior.drumBody + floor * 2
        let lowJump = bottom > 1.22 * baseline.bottom + floor &&
            (bottom > 1.45 * prior.bottom + floor || spectrum.sub > 1.65 * prior.sub + floor * 2)
        let isolatedBody = bodyJump && spectrum.drumBody > 1.55 * baseline.drumBody + floor * 2
        if low == nil, onset - lastLow > 0.055,
           bottom > max(floor * 3, lowPeak * 0.12),
           lowJump || isolatedBody {
            low = DrumAttack(time: onset, before: prior, frame: spectrum)
        }
        let noisyBody = bodyJump && snap > 1.22 * prior.snap && air > 1.12 * prior.air
        if mid == nil, onset - lastSnare > 0.027,
           snap > max(floor, snapPeak * 0.07),
           (snap > 1.20 * baseline.snap + floor && snap > 1.38 * prior.snap + floor) || noisyBody {
            mid = DrumAttack(time: onset, before: prior, frame: spectrum)
        }
        if high == nil, onset - lastHigh > 0.055,
           air > max(floor, airPeak * 0.045),
           (air > 1.20 * baseline.air + floor && air > 1.36 * prior.air + floor) ||
           (spectrum.shimmer > 1.27 * prior.shimmer + floor * 0.65 &&
            spectrum.shimmer > baseline.shimmer * 1.11 + floor * 0.5) {
            high = DrumAttack(time: onset, before: prior, frame: spectrum)
        }

        if var attack = mid {
            attack.measure(spectrum)
            if snap > attack.peak.snap { attack.peak = spectrum }
            if time - attack.onset >= 0.024 {
                let peak = attack.peak
                let amount = max(0, peak.snap - attack.before.snap)
                let body = max(0, peak.drumBody - attack.before.drumBody)
                let balance = peak.snap / max(floor, attack.airPeak)
                let metal = peak.shimmer / max(floor, peak.air)
                let impact = max(0, attack.bottomPeak - 0.38 * attack.before.bottom)
                let decay = (peak.snap - snap) / max(floor, amount)
                let hasWires = peak.snapSpread > 0.54 && peak.airSpread > 0.34 && peak.air > peak.snap * 0.23
                let hasBody = body > amount * 0.6 && peak.drumBody > peak.sub * 0.42
                if hasWires, amount > max(floor * 1.4, 0.06 * snapPeak),
                   peak.snap > 0.39 * impact, amount > 0.19 * impact || peak.snap > 0.57 * impact, metal < 0.69,
                   balance > 0.52 || (balance > 0.33 && hasBody),
                   decay > 0.06 || hasBody || balance > 0.94 {
                    let confidence = 0.44 + 0.32 * peak.snapSpread + 0.17 * min(1, balance)
                    hits.append(attack.hit(.snare, amount, snapPeak, confidence))
                    lastSnare = attack.onset
                }
                mid = nil
            } else {
                mid = attack
            }
        }

        if var attack = low {
            attack.measure(spectrum)
            if bottom > attack.peak.bottom {
                attack.peak = spectrum
            }
            if time - attack.onset < 0.021, bottom > attack.before.bottom * 1.32 {
                attack.earlyPitch = max(attack.earlyPitch, spectrum.lowPeak)
            }
            if time - attack.onset >= 0.04 {
                let peak = attack.peak
                let amount = max(0, peak.bottom - attack.before.bottom)
                let decay = (peak.bottom - bottom) / max(floor, amount)
                let finalPitch = bottom > peak.bottom * 0.18 ? spectrum.lowPeak : peak.lowPeak
                let sweep = max(peak.lowPeak, attack.earlyPitch) - finalPitch
                let oscillator = spectrum.sub > bottom * 0.80 && spectrum.tone < bottom * 0.016 &&
                    spectrum.snap < bottom * 0.003 && spectrum.air < bottom * 0.003
                let cleanBurst = oscillator && spectrum.crest < attack.crest * 0.91 && finalPitch < 98
                let isKick = cleanBurst || finalPitch < 81 || (finalPitch < 100 && sweep > 54)
                let tonal = peak.tone > peak.bottom * 0.66 || peak.snap > peak.bottom * 0.83
                let transient = attack.snapPeak - attack.before.snap > amount * 0.036 ||
                    attack.airPeak - attack.before.air > amount * 0.029
                let resonant = sweep > (isKick ? 17 : 9) || decay > 0.18 || (transient && decay > 0.07)
                let subRise = (attack.subPeak - attack.before.sub) / peak.bottom
                let bodyRise = (attack.bodyPeak - attack.before.drumBody) / peak.bottom
                let reattack = attack.onset - lastLow < 0.15 && sweep > 45 && subRise > 0.12 && bodyRise > 0.28
                let floorTom = finalPitch < 132 && subRise > 0.38 &&
                    ((transient && (sweep > 10 || decay > 0.13)) || (sweep > 16 && decay > 0.24))
                let strongAttack = isKick ? ((subRise > 0.39 || reattack) && attack.subPeak > 0.67 * peak.bottom) :
                    (floorTom || (bodyRise > 0.36 && (transient || sweep > 22 || attack.before.bottom < 0.26 * peak.bottom)))
                let overlapsSnare = abs(attack.onset - lastSnare) < 0.040
                let headMotion = sweep > 18 || attack.before.bottom < peak.bottom * 0.20 ||
                    (transient && attack.earlyPitch > 103 && sweep > 6)
                let click = attack.airPeak - attack.before.air > peak.bottom * 0.022 &&
                    (peak.airSpread > 0.41 || peak.snapSpread > 0.51 || peak.tone < peak.bottom * 0.24)
                let fallingHead = sweep > (isKick ? 29 : 11) && peak.snapSpread > 0.52 &&
                    attack.airPeak > peak.bottom * 0.028 && peak.tone < peak.bottom * 0.55
                let pureDecay = isKick && decay > 0.17 && peak.tone < peak.bottom * 0.10 &&
                    peak.snap < peak.bottom * 0.024
                let impact = max(amount, (isKick ? subRise : bodyRise) * peak.bottom)
                let acoustic = resonant && (33...246).contains(finalPitch) && (click || fallingHead || pureDecay)
                if oscillator ? cleanBurst : acoustic, strongAttack, impact > max(floor * 3, lowPeak * 0.12),
                   !isKick || headMotion,
                   !overlapsSnare || (isKick && spectrum.sub > spectrum.drumBody && sweep > 20),
                   !tonal || (isKick && peak.sub > peak.tone * 1.2) {
                    let stablePitch = max(min(previous.lowPeak, prior.lowPeak),
                                          min(finalPitch, max(previous.lowPeak, prior.lowPeak)))
                    let voice: DrumVoice = isKick ? .kick : (stablePitch < 151 ? .tomLow : .tomHigh)
                    let evidence = analysisUnit(sweep / 46) + analysisUnit(decay * 2)
                    hits.append(attack.hit(voice, impact, lowPeak, 0.52 + 0.23 * evidence))
                    lastLow = attack.onset
                }
                low = nil
            } else {
                low = attack
            }
        }

        if var attack = high {
            attack.measure(spectrum)
            if time - attack.onset < 0.017 {
                attack.earlyMetal = max(attack.earlyMetal, spectrum.shimmer / max(floor, air))
            }
            if air > attack.peak.air { attack.peak = spectrum }
            if time - attack.onset >= 0.052 {
                let peak = attack.peak
                let amount = max(0, peak.air - attack.before.air)
                let tail = max(0, air - attack.before.air * 0.72) / max(floor, peak.air - attack.before.air * 0.72)
                let balance = max(0, peak.snap - attack.before.snap) / max(floor, amount)
                let metal = peak.shimmer / max(floor, peak.air)
                let impact = max(0, attack.bottomPeak - 0.38 * attack.before.bottom)
                let overlapsSnare = abs(attack.onset - lastSnare) < 0.044
                let bright = metal > 0.47 || balance < 0.46
                let broadWash = metal > 0.27 && metal < 0.53 && tail > 0.54 && peak.airSpread > 0.42
                let layered = overlapsSnare && attack.earlyMetal > max(0.56, metal + 0.135) && metal < 0.57
                let overWash = attack.before.air > peak.air * 0.44 && attack.earlyMetal > 0.56 &&
                    peak.shimmer > attack.before.shimmer * 1.24 && tail < 0.61
                if peak.airSpread > 0.20, amount > max(floor * 1.25, airPeak * 0.055),
                   peak.air > 0.085 * impact || (metal > 0.79 && peak.air > 0.063 * impact), bright || broadWash || layered,
                   !overlapsSnare || layered || (metal > 0.69 && balance < 0.65),
                   tail < 0.90 || (tail < 1.08 && (broadWash || balance < 0.39)) {
                    let longWash = broadWash || (tail > 0.75 && metal > 0.81 && balance < 0.45)
                    let voice: DrumVoice = layered || overWash ? .hat : (longWash ? .crash : (tail > 0.40 ? .openHat : .hat))
                    let confidence = 0.38 + 0.36 * peak.airSpread + 0.16 * analysisUnit(1 - balance * 2)
                    hits.append(attack.hit(voice, amount, airPeak, confidence))
                    lastHigh = attack.onset
                }
                high = nil
            } else {
                high = attack
            }
        }

        baseline.sub += 0.11 * (spectrum.sub - baseline.sub)
        baseline.drumBody += 0.11 * (spectrum.drumBody - baseline.drumBody)
        baseline.snap += 0.11 * (snap - baseline.snap)
        baseline.air += 0.11 * (air - baseline.air)
        baseline.shimmer += 0.11 * (spectrum.shimmer - baseline.shimmer)
        prior = previous
        previous = spectrum
        return hits
    }
}

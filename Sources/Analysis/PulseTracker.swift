import Foundation

private struct PulseObservation {
    var time: Double
    var weight: Double
}

private struct PulseFit {
    var bpm: Double = 0
    var anchor: Double = 0
    var score: Double = 0
    var coverage: Double = 0
    var subdivisionSupport: Double = 0
    var count = 0
    var weakAccents = false
}

private struct PulseWindow {
    private var points: [PulseObservation] = []
    private var histogram = [Double](repeating: 0, count: 32)
    private var total: Double = 0
    private var strongest: Double = 0
    private var span: Double = 0
    private var origin: Double = 0
    private var timeWeight: Double = 0

    init(observations: [PulseObservation], seconds: Double) {
        guard let last = observations.last else { return }
        origin = last.time
        for event in observations.reversed() {
            let age = origin - event.time
            if age > seconds { break }
            let recency = 1 / (1 + age * age / 10)
            let weight = event.weight * recency
            points.append(PulseObservation(time: age, weight: weight))
            span = age
            total += weight
            timeWeight += recency
            strongest = max(strongest, event.weight)
        }
    }

    mutating func fit(_ bpm: Double) -> PulseFit {
        guard bpm > 0, points.count >= 3, span > 0.61 else { return PulseFit() }
        let rate = bpm / 60
        for index in histogram.indices { histogram[index] = 0 }
        for point in points {
            let bin = Int(point.time * rate * 32 + 0.5) & 31
            histogram[bin] += point.weight
        }
        var mode = 0
        var best: Double = 0
        for bin in histogram.indices where histogram[bin] > 0 {
            let close = histogram[(bin + 1) & 31] + histogram[(bin + 31) & 31]
            let near = histogram[(bin + 2) & 31] + histogram[(bin + 30) & 31]
            let sum = histogram[bin] + 0.86 * close + 0.54 * near
            if sum > best { mode = bin; best = sum }
        }
        let phase = Double(mode) / 32
        var aligned = 0
        var mass: Double = 0
        var offset: Double = 0
        var position: Double = 0
        var cross: Double = 0
        var spread: Double = 0
        var gridMass: Double = 0
        var latestOffset: Double?
        let tolerance = min(0.18, max(0.09, rate * 0.075))
        let gridWidth = min(0.069, rate * 0.040)
        for point in points {
            let beats = point.time * rate - phase
            let nearest = beats.rounded()
            let error = beats - nearest
            let toGrid = (error - (error * 4).rounded() * 0.25) / gridWidth
            gridMass += point.weight * max(0, 1 - toGrid * toGrid)
            let ratio = error / tolerance
            guard abs(ratio) < 1 else { continue }
            let weight = point.weight * (1 - ratio * ratio)
            mass += weight
            offset += weight * error
            position += weight * nearest
            cross += weight * nearest * error
            spread += weight * nearest * nearest
            if abs(ratio) < 0.8, point.weight * (1 + point.time * point.time / 10) > strongest * 0.40 {
                aligned += 1
                if latestOffset == nil, point.time < 0.6 { latestOffset = error }
            }
        }
        guard mass > 0, aligned >= 3 else { return PulseFit() }
        let effectiveSlots = (1 + rate * span) * timeWeight / Double(points.count)
        let coverage = min(1, mass / max(0.001, strongest * effectiveSlots * 0.90))
        let purity = mass / total
        let quality = sqrt(coverage * purity)
        let variance = spread - position * position / mass
        let slope = variance > 0.01 ? (cross - position * offset / mass) / variance : 0
        let corrected = max(-0.014, min(0.014, slope))
        var intercept = (offset - corrected * position) / mass
        if let latestOffset, abs(latestOffset - intercept) < tolerance * 0.7 {
            intercept += 0.45 * (latestOffset - intercept)
        }
        return PulseFit(bpm: bpm / (1 + corrected), anchor: origin - (phase + intercept) / rate,
                        score: quality, coverage: coverage, subdivisionSupport: gridMass / total, count: aligned,
                        weakAccents: strongest < 0.20)
    }

    mutating func bestFit(prior: Double) -> PulseFit {
        var best = PulseFit()
        var maximum: Double = 0
        for candidate in 51...205 {
            let match = fit(Double(candidate))
            let consistent = abs(match.bpm - prior) < 0.03 * prior
            let rating = match.score * (consistent ? 1.045 : 1)
            if rating > maximum { maximum = rating; best = match }
        }
        return best
    }

    mutating func alternative(for best: PulseFit) -> PulseFit {
        let slower = best.bpm >= 100 ? fit(best.bpm * 0.5) : PulseFit()
        let faster = best.bpm <= 105 ? fit(best.bpm * 2) : PulseFit()
        return faster.score >= slower.score ? faster : slower
    }
}

struct PulseTracker {
    private var observations: [PulseObservation] = []
    private var anchor: Double = 0
    private var bpm: Double = 0
    private var confidence: Float = 0
    private var alternate: Double = 0
    private var ambiguity: Float = 0
    private var lastUpdate: Double = -1
    private var lastStable: Double = -10
    private var lastAccent: Double = -1
    private var fluxMean: Float = 0
    private var changed = false

    private mutating func observe(at time: Double, weight: Double) {
        let event = PulseObservation(time: time, weight: weight)
        if let last = observations.last, time - last.time < 0.075 {
            guard weight > last.weight else { return }
            observations[observations.count - 1] = event
        } else {
            if observations.count == 128 { observations.removeFirst() }
            observations.append(event)
        }
        changed = true
    }

    private mutating func estimate(at time: Double) {
        changed = false
        lastUpdate = time
        var full = PulseWindow(observations: observations, seconds: 9)
        var match = full.bestFit(prior: bpm)
        var other = full.alternative(for: match)
        if let first = observations.first, time - first.time > 4.2 {
            var recent = PulseWindow(observations: observations, seconds: 3.8)
            let local = recent.bestFit(prior: bpm)
            let drifting = abs(local.bpm - match.bpm) < match.bpm * 0.06 && local.score > match.score + 0.045
            if local.count >= 4, local.score > 0.72,
               match.score < 0.6 || drifting || local.score > recent.fit(match.bpm).score + 0.12 {
                match = local
                other = recent.alternative(for: match)
            }
        }
        guard match.score > 0.50, match.coverage > 0.33 else {
            confidence *= 0.68
            return
        }
        let near = abs(match.bpm - bpm) < bpm * 0.08
        let maturity = analysisUnit(Float(match.count - (match.weakAccents ? 4 : 2)) / 2)
        let quality = analysisUnit(Float(match.score - 0.49) * 3.25)
        let support = analysisUnit(Float(match.subdivisionSupport - 0.43) * 2.3)
        let structured = support * analysisUnit(Float(match.coverage) * 1.45)
        let reliability = match.weakAccents ? analysisUnit(Float(match.score - 0.6) * 4) : 1
        let candidate = max(quality, structured) * maturity * reliability
        if !near, candidate < 0.53, time - lastStable < 1.65 {
            confidence *= 0.93
            return
        }
        if near {
            let period = 60 / bpm
            let projected = anchor + ((match.anchor - anchor) / period).rounded() * period
            if abs(match.anchor - projected) > period * 0.18, time - lastStable < max(2.2, period * 3) {
                confidence *= 0.96
                return
            }
            anchor = projected + (match.anchor - projected) * 0.77
            bpm += (match.bpm - bpm) * 0.72
        } else {
            bpm = match.bpm
            anchor = match.anchor
        }
        alternate = other.bpm
        ambiguity = analysisUnit(Float(other.score / match.score - 0.62) / 0.38)
        let target = candidate * (1 - 0.24 * ambiguity)
        if target >= 0.54 { lastStable = time }
        confidence = near ? max(target, confidence * 0.88) : target
    }

    mutating func update(_ frame: inout AudioFeatures, flux: Float, reference: Float, delay: Double) {
        let time = frame.time
        if flux > max(0.0009, 3.3 * fluxMean, 0.073 * reference), time - lastAccent > 0.10 {
            observe(at: max(0, time - delay), weight: 0.15)
            lastAccent = time
        }
        fluxMean += 0.075 * (flux - fluxMean)
        for hit in frame.hits {
            let weight: Double
            switch hit.voice {
            case .kick, .snare: weight = 1
            case .tomLow, .tomHigh: weight = 0.60
            case .crash: weight = 0.40
            case .hat, .openHat: weight = 0.22
            }
            observe(at: hit.time, weight: weight * (0.70 + 0.30 * Double(hit.strength)))
        }
        guard let last = observations.last else { return }
        let silence = time - last.time
        if silence > max(1.6, 2.6 * 60 / max(60, bpm)) {
            self = PulseTracker()
            return
        }
        if changed, observations.count >= 3, time - lastUpdate >= 0.09 { estimate(at: time) }
        guard bpm > 0 else { return }
        let age = silence * bpm / 60
        let strength = confidence * analysisUnit(Float(2.35 - age))
        guard strength > 0.12 else { return }
        frame.bpm = bpm
        let beats = (time - anchor) * bpm / 60
        frame.phase = beats - floor(beats)
        frame.confidence = strength
        frame.alternateBPM = alternate
        frame.tempoAmbiguity = ambiguity
    }
}

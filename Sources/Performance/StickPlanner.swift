import Foundation
import simd

enum Limb: Int, CaseIterable, Codable {
    case left, right, pedal

    var side: Float { self == .left ? -1 : 1 }
}

enum Kit {
    static func surface(_ voice: DrumVoice) -> Vec {
        switch voice {
        case .kick: Vec(0,0.40,0.2755)
        case .snare: Vec(-0.49,0.76,0.37)
        case .tomLow: Vec(0.55,0.73,0.34)
        case .tomHigh: Vec(0.025,0.965,0.52)
        case .hat, .openHat: Vec(0.865,1.06,0.334)
        case .crash: Vec(-0.928,1.212,0.42)
        }
    }

    static func aim(_ voice: DrumVoice, _ index: Int) -> Vec {
        let anchor = surface(voice)
        let offset = noise(index * 3) - 0.5
        switch voice {
        case .kick: return anchor
        case .hat, .openHat, .crash:
            let point = voice == .crash ? Vec(0.19,0,0.048 + offset * 0.14) : Vec(-0.123,0,0.04 + offset * 0.08)
            let radial = length(point) / cymbalWidth(voice)
            return anchor + point + axisY * ((0.04 - (radial - 0.13) * (0.28 / 0.37)) * 0.106)
        default: return anchor + Vec(offset * 0.118,0,(noise(index * 3 + 1) - 0.5) * 0.098)
        }
    }

    static func cymbalWidth(_ voice: DrumVoice) -> Float { voice == .crash ? 0.64 : 0.458 }
}

struct Strike: Codable {
    let limb: Limb
    let voice: DrumVoice
    let detected: Double
    let contact: Double
    let strength: Float
    let aim: Vec
    let lead: Double
    var forecast = false
    var confirmed = true
}

struct StickPose {
    var grip: Vec
    var tip: Vec
    var contact: Strike?
}

extension Array {
    func firstIndexAfter(_ time: Double, by key: KeyPath<Element, Double>) -> Int {
        var lower = 0
        var upper = count
        while lower < upper {
            let center = (lower + upper) / 2
            if self[center][keyPath: key] > time { upper = center } else { lower = center + 1 }
        }
        return lower
    }
}

struct StrikeWindow {
    var previous: Strike?
    var next: Strike?

    func impulse(_ time: Double, _ rate: Float) -> Float {
        guard let previous else { return 0 }
        return previous.strength * exp(-rate * max(0,Float(time - previous.contact)))
    }

    func pressure(at time: Double, dwell: Float) -> Float {
        let age = Float(time - (previous?.contact ?? -10))
        let release = 1 - ramp(dwell,0.125 + 0.035 * (previous?.strength ?? 0),age)
        guard let next else { return release }
        let travel = min(0.093,Float(next.lead),Float(next.contact - (previous?.contact ?? -10)) * 0.68)
        return max(release,1 - ramp(dwell,travel,Float(next.contact-time)))
    }

    func pose(_ limb: Limb, at time: Double, clock: Float, ready: Float, dwell: Float, trick: Float = 0) -> StickPose {
        let side = limb.side
        let breath = sin(clock * 2.2 + side) * 0.018
        let home = Vec(side * 0.45, 0.94 + breath, 0.155)
        var grip = home
        var direction = normalize(Vec(side * 0.45,0.42 + breath * 5,0.75))
        var impact: Strike?
        let age = Float(time - (previous?.contact ?? -10))
        func geometry(_ strike: Strike) -> (Vec, Vec) {
            let pivot = Vec(side * 0.55, 1.085, -0.128)
            let target = strike.aim + axisY * 0.0165
            if strike.voice == .crash || strike.voice == .hat || strike.voice == .openHat {
                let high = strike.voice == .crash
                let forward = target.z - (high ? 0.279 : 0.14)
                let slope: Float = high ? -0.016 : -0.075
                let lateral = sqrt(max(0.001,0.478 * 0.478 - forward * forward - slope * slope))
                let shaft = Vec(lateral * side,slope,forward)
                return (target - shaft,normalize(shaft))
            }
            var vector = target - pivot
            vector.y = min(-0.07, (vector.y - 0.04) * 0.88)
            vector.z += 0.175 * (1 - ramp(0.08,0.51,-side * strike.aim.x))
            let unitVector = normalize(vector)
            return (target - unitVector * 0.478, unitVector)
        }
        if let previous, age < 0.43 {
            let (rest, path) = geometry(previous)
            let rebound = max(0,age - dwell)
            let release = 1 - ramp(0.115,0.405,age)
            let recoil = sin(min(1,rebound / 0.235) * .pi) * exp(-4.2 * rebound)
            let lift = recoil * (0.56 + 0.64 * previous.strength)
            grip = blend(home,rest + Vec(side * lift * 0.036,lift * 0.18,-lift * 0.05),release)
            direction = normalize(blend(direction,normalize(path + axisY * lift * 1.65),release))
            if age <= dwell { impact = previous }
        }
        if let next {
            let until = Float(next.contact - time)
            let available = Float(next.contact - (previous?.contact ?? -10))
            let reach = min(Float(next.lead),available - dwell)
            if until <= reach && reach > 0.001 {
                let (rest, path) = geometry(next)
                let progress = unit((reach - until) / max(0.001,reach - dwell))
                let whip = pow(max(0,sin(progress * Float.pi)), 1.18) * min(1,reach / 0.116)
                let lift = (0.34 + 0.66 * next.strength) * whip
                let approach = ramp(0,0.83,progress)
                grip = blend(grip,rest,approach) + Vec(side * 0.042,0.204,-0.064) * lift
                direction = normalize(blend(direction,path,ease(progress)) + axisY * lift * 1.33)
                if until <= dwell { impact = next }
            }
        }
        let restWeight = ramp(0.115,0.405,age) * ramp(dwell,min(0.151,Float(next?.lead ?? 0.151)),Float((next?.contact ?? time+1)-time))
        if limb == .left, ready < 1 {
            let idle = (1 - ready) * restWeight
            let palm = Vec(-0.48,1.076 + breath,0.07)
            grip = blend(grip,palm,idle)
            let balance = Vec(-0.16 + 0.10 * sin(clock*2.2),0.96,0.18 + 0.06 * cos(clock*2))
            direction = normalize(blend(direction,balance,idle))
        }
        if trick > 0 && trick < 1 {
            let lift = sin(trick * Float.pi) * restWeight
            grip += Vec(side * 0.065,0.12,0) * lift
            let spun = roll(trick * tau * side).point(direction)
            direction = normalize(blend(direction,spun,restWeight))
        }
        var advance: Float = 0
        for station: Float in [-0.151,0,0.1195,0.239,0.3585,0.478] {
            let point = grip + direction * station
            let cheek = min(0.309,(point.y-1.047) * 1.55 - 0.224 + 0.089 * ramp(1.09,1.21,point.y))
            let margin = cheek - 0.077 * ramp(0.21,0.593,abs(point.x))
            advance = max(advance,margin - point.z)
        }
        grip.z += advance
        return StickPose(grip: grip, tip: grip + direction * 0.478, contact: impact)
    }
}

struct StickPlanner {
    let live: Bool
    var advanced = true
    private var pending: [DrumHit] = []
    private var recent: [DrumVoice:[Double]] = [:]
    private(set) var limbs = Array(repeating: [Strike](), count: 3)
    private(set) var skipped = 0
    private(set) var sequence = 0

    init(live: Bool, advanced: Bool = true) {
        self.live = live
        self.advanced = advanced
    }

    mutating func hear(_ frame: AudioFeatures) {
        if !frame.hits.isEmpty {
            pending.append(contentsOf: frame.hits)
            pending.sort { first, second in
                if first.time == second.time { return first.strength > second.strength }
                return first.time < second.time
            }
        }
        let through = frame.time - (live ? 0 : 0.156)
        while let hit = pending.first, hit.time <= through {
            pending.removeFirst()
            assign(hit, now: frame.time, likely: pending.first)
        }
        if live && advanced { forecast(frame) }
    }

    mutating func finish() {
        while !pending.isEmpty {
            let hit = pending.removeFirst()
            assign(hit, now: hit.time, likely: pending.first)
        }
    }

    mutating func trim(before cutoff: Double) {
        for index in limbs.indices {
            let drop = limbs[index].firstIndexAfter(cutoff,by: \.contact)
            if drop > 0 { limbs[index].removeFirst(drop) }
        }
    }

    func window(_ limb: Limb, at time: Double) -> StrikeWindow {
        let track = limbs[limb.rawValue]
        let index = track.firstIndexAfter(time,by: \.contact)
        return StrikeWindow(previous: index > 0 ? track[index - 1] : nil,
                            next: index < track.count ? track[index] : nil)
    }

    private mutating func assign(_ hit: DrumHit, now: Double, likely: DrumHit?) {
        if live {
            var history = recent[hit.voice] ?? []
            history.append(hit.time)
            recent[hit.voice] = Array(history.suffix(24))
            for limb in limbs.indices {
                if let index = limbs[limb].lastIndex(where: { !$0.confirmed && ($0.voice == hit.voice || ($0.voice == .hat && hit.voice == .openHat)) && abs($0.contact - hit.time) < 0.065 }) {
                    if limbs[limb][index].voice == hit.voice { limbs[limb][index].confirmed = true }
                    return
                }
            }
        }
        let contact = live ? max(hit.time,now + 0.030) : hit.time
        let aim = Kit.aim(hit.voice,sequence)
        let lead = live ? 0.036 : 0.145 + Double(hit.strength) * 0.055
        place(hit, contact: contact, aim: aim, lead: lead, likely: likely, isForecast: false)
    }

    private mutating func place(_ hit: DrumHit, contact: Double, aim: Vec, lead: Double, likely: DrumHit?, isForecast: Bool) {
        let candidates: [Limb] = hit.voice == .kick ? [.pedal] : [.left,.right]
        var best: Limb?
        var landing = aim
        var cost: Float = 1000
        for limb in candidates {
            var point = aim
            if advanced && aim.x * limb.side < 0 && (hit.voice == .snare || hit.voice == .tomLow) {
                point.x = Kit.surface(hit.voice).x + limb.side * 0.124 + (point.x - Kit.surface(hit.voice).x) * 0.48
                point.z -= 0.045
            }
            let track = limbs[limb.rawValue]
            let last = track.last
            let delta = Float(contact - (last?.contact ?? -99))
            let travel = last.map { distance(point,$0.aim) } ?? 0
            let recovery: Float = limb == .pedal ? 0.072 : (advanced ? 0.078 + 0.063 * travel : 0.098)
            guard delta >= recovery else { continue }
            let crossing = max(-limb.side * point.x,0)
            if advanced && crossing > 0.54 { continue }
            if advanced && crossing > 0.22 {
                let other = limb == .left ? Limb.right : .left
                if limbs[other.rawValue].suffix(4).contains(where: {
                    $0.aim.x * other.side < -0.22 && abs($0.contact - contact) < 0.238
                }) { continue }
            }
            let fatigue: Float = last == nil ? 0 : exp(-delta * 5.5)
            let preferred = (aim.x < 0 ? Limb.left : .right)
            var score: Float = limb == preferred ? 0 : 0.44
            if advanced {
                score += crossing * 1.38 + travel * fatigue * 1.25 + fatigue * 2.65
                if let likely, likely.voice != .kick, likely.time - hit.time < 0.115 {
                    let anticipated = Kit.surface(likely.voice)
                    score += max(0,limb.side * anticipated.x) * 1.45
                }
                if last?.voice == hit.voice && delta < 0.21 && abs(aim.x) < 0.6 { score += 0.8 }
            }
            if score < cost { cost = score; best = limb; landing = point }
        }
        guard let best else { if !isForecast { skipped += 1 }; return }
        sequence += 1
        limbs[best.rawValue].append(Strike(limb: best,voice: hit.voice,detected: hit.time,contact: contact,
                                            strength: hit.strength,aim: landing,lead: lead,
                                            forecast: isForecast,confirmed: !isForecast))
    }

    private mutating func forecast(_ frame: AudioFeatures) {
        guard !frame.isSilent, frame.bpm > 0, frame.confidence > 0.54 else {
            if frame.isSilent {
                for index in limbs.indices {
                    if let last = limbs[index].last, !last.confirmed && last.contact > frame.time {
                        limbs[index].removeLast()
                    }
                }
            }
            return
        }
        let period = 60 / frame.bpm
        for voice in [DrumVoice.kick,.snare,.hat] {
            guard let history = recent[voice], history.count >= 4 else { continue }
            let horizon = frame.time + 0.121
            for multiple in [0.5,1.0,2.0] {
                let spacing = period * multiple
                guard (0.16...2.12).contains(spacing),
                      let anchor = history.last(where: { abs($0 + spacing - horizon) <= 0.006 }) else { continue }
                let phase = (frame.phase + (anchor + spacing - frame.time) / period) * 2
                guard abs(phase - phase.rounded()) < 0.14 else { continue }
                let tolerance = min(0.032,spacing * 0.087)
                var projected = anchor + spacing
                var agreements = 1
                for step in 1...4 {
                    let expected = anchor - Double(step) * spacing
                    if let previous = history.last(where: { abs($0 - expected) < tolerance }) {
                        projected += previous + Double(step+1) * spacing
                        agreements += 1
                    } else if step < 3 { break }
                }
                guard agreements >= 4 else { continue }
                let target = projected / Double(agreements)
                guard !limbs.contains(where: { $0.last?.voice == voice && abs(($0.last?.contact ?? 0) - target) < 0.097 }) else { break }
                let prediction = DrumHit(time: target,voice: voice,strength: 0.66,confidence: frame.confidence)
                place(prediction,contact: target,aim: Kit.aim(voice,sequence),lead: 0.127,likely: nil,isForecast: true)
                break
            }
        }
    }
}

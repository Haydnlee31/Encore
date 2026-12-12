import Foundation

struct Experiments: OptionSet, Sendable {
    let rawValue: Int
    static let limbs = Experiments(rawValue: 1)
    static let parts = Experiments(rawValue: 2)
    static let memory = Experiments(rawValue: 4)
    static let audience = Experiments(rawValue: 8)
    static let tracking = Experiments(rawValue: 16)
    static let rooftop = Experiments(rawValue: 32)
    static let replay = Experiments(rawValue: 64)
    static let standard: Experiments = [.limbs,.parts,.memory,.audience,.rooftop,.replay]
}

struct Direction {
    var moment = Moment()
    private var entered = 0.0
    private var silenceSince: Double? = 0
    private var soundingSince: Double?
    private var lastImpact = -10.0
    private var lastBeat = -10.0
    private var lastLook = -10.0
    private var lastCue = -10.0
    private var lastTrick = -10.0
    private var lastPeak = -30.0
    private var lastAttack = -10.0
    private var lastStrum = -10.0
    private var lastPluck = -10.0
    private var lastChord = -10.0
    private var fingering = Fingering()
    private var previousPitch: Float = 0
    private var soloLine: Float = 0
    private var slideOrigin: Float = 0
    private var signatureStart: Float = -100
    private var lastKick = -10.0
    private var lastCrash = -10.0
    private var lastLull = -10.0
    private var lullLength: Float = 0
    private var baselineWeight: Float = 0
    private var densityWeight: Float = 0
    private var slowAir: Float = 0
    private var fastPower: Float = 0
    private var bodyPower: Float = 0
    private var slowPower: Float = 0
    private var density: Float = 0
    private var slowDensity: Float = 0
    private var highRate: Float = 0
    private var lowRate: Float = 0
    private var air: Float = 0
    private var anticipation: Float = 0
    private var peakPower: Float = 0
    private var sparse: Float = 0
    private var previousPhase: Double = 0
    private var beatAge: Float = 0
    private var priorSilence: Float = 0
    private var backing: Float = 0
    private var phraseMemory = PhraseMemory()
    private var coverage = Coverage()
    private var heldUntil: Double = 0
    private var afterglow: Double = 0
    private(set) var metrics = Intensity()

    struct Intensity {
        var fast: Float = 0
        var body: Float = 0
        var slow: Float = 0
        var hits: Float = 0
        var trend: Float = 0
        var high: Float = 0
    }

    private mutating func enter(_ chapter: Chapter, at time: Double) {
        guard moment.chapter != chapter else { return }
        moment.chapter = chapter
        entered = time
        if chapter == .peak {
            lastPeak = time
            peakPower = max(0.0001,bodyPower,fastPower * 0.70)
            lastCue = time
        }
        if chapter == .recovery { afterglow = time }
    }

    mutating func update(_ feature: AudioFeatures, options: Experiments) -> Moment {
        let time = feature.time
        let delta = Float(min(0.1,max(0.001,time - moment.time)))
        func slew(_ previous: Float, _ next: Float, _ attack: Float, _ release: Float) -> Float {
            let rate = previous < next ? attack : release
            return blend(previous,next,1 - exp(-delta / rate))
        }
        let quiet = feature.isSilent
        if quiet {
            if silenceSince == nil { silenceSince = time }
        } else {
            if let start = silenceSince {
                priorSilence = Float(time - start)
                if priorSilence > 3.5 {
                    soundingSince = nil
                    phraseMemory = PhraseMemory()
                    moment.repeatCount = 0
                    moment.motif = 0
                    signatureStart = -100
                    moment.beatNumber = 0
                    lastPeak = -30
                    baselineWeight = 0
                    densityWeight = 0
                    slowPower = 0
                    slowDensity = 0
                    slowAir = 0
                    lastBeat = -10
                    moment.phrase = 0
                }
                lastAttack = time
            }
            silenceSince = nil
            if soundingSince == nil { soundingSince = time; lastAttack = time }
        }
        let silentFor = time - (silenceSince ?? time)
        let musicFor = time - (soundingSince ?? time)
        let dwell = time - entered
        let rms = quiet ? 0 : feature.rms
        fastPower = slew(fastPower,rms,0.046,0.125)
        bodyPower = slew(bodyPower,rms,0.66,0.83)
        if !quiet {
            slowPower = slew(slowPower,rms,5.8,5.8)
            baselineWeight = slew(baselineWeight,1,5.8,5.8)
            slowAir = slew(slowAir,feature.high,5.8,5.8)
        }
        if rms < bodyPower * 0.42 { lullLength += delta } else { lullLength = 0 }
        if lullLength > 0.079 { lastLull = time }
        density *= exp(-delta / 0.90)
        highRate *= exp(-delta / 1.4)
        lowRate *= exp(-delta / 1.4)
        moment.kick *= exp(-delta * 12.4)
        moment.snare *= exp(-delta * 13)
        moment.pluck *= exp(-delta * 13)
        moment.pick *= exp(-delta * 11)
        moment.fingers *= exp(-delta * 7.2)
        var accent = false
        var cymbal = false
        for hit in feature.hits where hit.confidence > 0.18 {
            let weight = 0.43 + 0.57 * hit.strength
            density += weight
            lastImpact = time
            switch hit.voice {
            case .kick:
                lastKick = time
                moment.kick = max(moment.kick,weight)
                lowRate += weight
                accent = true
            case .tomLow,.tomHigh,.snare:
                moment.snare = max(moment.snare,weight)
                lowRate += weight * 0.67
                accent = true
            case .crash,.openHat,.hat:
                if hit.voice == .crash { lastCrash = time }
                highRate += weight
                cymbal = hit.voice != .hat
            }
        }
        if !quiet {
            slowDensity = slew(slowDensity,density,4.4,4.4)
            densityWeight = slew(densityWeight,1,4.4,4.4)
        }
        air = slew(air,feature.high,0.31,0.81)
        let pulse = feature.confidence > 0.3 && feature.bpm > 0 && feature.phase < previousPhase - 0.45
        let beat = !quiet && (pulse || (feature.confidence <= 0.30 && accent)) && time - lastBeat > 0.214
        previousPhase = feature.phase
        if beat {
            lastBeat = time
            moment.beatNumber += 1
            if moment.beatNumber % 8 == 0 && time - lastLook > 7.4 && density > 1.3 { lastLook = time }
            if moment.chapter == .peak && moment.beatNumber % 16 == 0 && time - lastCue > 6.2 { lastCue = time }
        }
        if options.contains(.memory), let match = phraseMemory.observe(feature, beat: beat) {
            moment.repeatCount = match.count
            moment.motif = match.motif
            signatureStart = moment.phrase
            if match.count > 0 { lastCue = time; lastLook = time }
        }
        let phraseAge = (moment.phrase - signatureStart) / tau
        let dip = ramp(0,0.31,phraseAge) * ramp(0.93,0.44,phraseAge)
        let echo = ramp(0.97,1.37,phraseAge) * ramp(2.18,1.58,phraseAge)
        moment.signature = (dip + echo * (0.52 + 0.43*moment.motif)) * moment.ready
        beatAge = Float(time - lastBeat)
        moment.beat = exp(-beatAge * 6.9) * (0.46 + 0.54 * feature.confidence)
        let reference = slowPower / max(0.001,baselineWeight)
        let ratio = bodyPower / max(0.0001,reference)
        let lift = fastPower / max(0.0001,reference)
        let contrast = density / max(1,slowDensity / max(0.001,densityWeight))
        let brightness = air - slowAir / max(0.001,baselineWeight)
        let growing = unit((ratio - 1.045) * 2.8) * 0.48 + unit((contrast - 1) * 1.9) * 0.28 + 0.24 * unit(brightness * 5.4)
        let busy = density > 2.25 && lowRate > 0.94 && (highRate > 0.36 || air > 0.22)
        let established = musicFor > 7.5 && slowDensity > 1.0 && feature.confidence > 0.37
        let ascent = established && busy && growing > 0.32 && ratio > 1.066 && (contrast > 1.15 || brightness > 0.08)
        let fizzle = !quiet && time - lastAttack < 1.26 && time - lastAttack > 0.17 && priorSilence > 0.25 && lift < 1.13
        let decay: Float = quiet && silentFor < 1.30 ? 0.13 : fizzle ? 6.8 : 0.52
        anticipation = min(5.5, max(0,anticipation + delta * (ascent ? 1 : -decay)))
        let impact = time - lastKick < 0.10 && (time - lastCrash < 0.10 || time - lastLull < 0.18)
        let downbeat = feature.phase < 0.22 || feature.phase > 0.91
        let arrival = impact && downbeat && busy && lift > 1.52 && (density > 3.05 || contrast > 1.32)
        let comeback = time - lastAttack < 0.36 && priorSilence > 0.22 && lift > 1.62 && accent && (cymbal || highRate > 1.2)
        let intensity = unit((feature.loudness * 0.5 + unit(density / 5) * 0.5) * (quiet ? 0 : 1))
        moment.force = slew(moment.force,intensity,0.14,0.54)
        metrics = Intensity(fast: fastPower,body: bodyPower,slow: slowPower,hits: density,trend: anticipation,high: highRate)
        if quiet {
            if silentFor > 4.2 || soundingSince == nil {
                enter(.idle,at: time)
                anticipation = 0
            } else if silentFor > 1.46 {
                if moment.chapter != .idle { enter(.recovery,at: time) }
            } else if silentFor > 0.13 && moment.chapter != .recovery && moment.chapter != .breakdown {
                if moment.chapter == .peak { heldUntil = time + 1.8 }
                enter(.breakdown,at: time)
            }
        } else if moment.chapter == .peak {
            peakPower = max(peakPower,bodyPower)
            if dwell > 5.1 && (bodyPower < peakPower * 0.475 || (density < 0.85 && time - lastImpact > 1.20)) {
                enter(.breakdown,at: time)
                heldUntil = time + 0.78
            }
        } else if moment.chapter == .breakdown && heldUntil > time && accent && fastPower > peakPower * 0.60 {
            enter(.peak,at: time)
        } else if established && time - lastPeak > 23 && anticipation > 1.92 && (arrival || comeback) &&
                    (moment.chapter == .rising || moment.chapter == .breakdown) && (dwell > 1.05 || comeback) {
            enter(.peak,at: time)
            anticipation = 0
        } else if moment.chapter == .idle || moment.chapter == .recovery {
            enter(.intimate,at: time)
        } else if moment.chapter == .breakdown {
            if dwell > 0.63 && time > heldUntil && (!fizzle || anticipation < 0.68) {
                enter(anticipation > 1.1 ? .rising : (density > 1.5 ? .groove : .intimate),at: time)
            }
        } else if dwell > 1.12 {
            if anticipation > 0.96 && time - lastPeak > 21 { enter(.rising,at: time) }
            else if moment.chapter == .rising && anticipation < 0.58 { enter(.groove,at: time) }
            else if moment.chapter == .intimate && density > 1.56 && lowRate > 0.55 { enter(.groove,at: time) }
            else if moment.chapter == .groove && density < 0.65 && time - lastImpact > 1.4 { enter(.intimate,at: time) }
        }
        let performing: Float = moment.chapter == .idle || moment.chapter == .recovery ? 0 : 1
        let isPeak = moment.chapter == .peak || (moment.chapter == .breakdown && time < heldUntil)
        moment.ready = slew(moment.ready,performing,accent ? 0.026 : 0.108,0.65)
        moment.handsFree = unit(moment.handsFree + delta * (performing > 0 ? (accent || density > 1.1 ? 3.83 : 1.65) : -0.96))
        moment.light = slew(moment.light,quiet && silentFor > 2.3 ? 0 : (quiet && soundingSince == nil ? 0 : 1),0.043,0.69)
        moment.build = slew(moment.build,isPeak ? 0 : unit(anticipation / 3.65),0.34,0.67)
        moment.arena = slew(moment.arena,isPeak ? 1 : 0,0.51,1.03)
        moment.harmony = slew(moment.harmony,quiet ? 0 : feature.harmonicLayers,0.34,1.31)
        let song = !quiet && feature.mid > 0.11 && moment.harmony > 0.54
        let patience: Float = sparse > 5.1 && density < 1.19 && silentFor < 1.17 ? 0.18 : 2.2
        sparse = max(0,min(8,sparse + delta * (song && density < 0.87 ? 1 : -patience)))
        let intimate = moment.chapter == .intimate || (moment.chapter == .breakdown && silentFor < 1.17)
        let rooftop: Float = options.contains(.rooftop) && intimate ? ramp(3.7,7,sparse) : 0
        moment.stars = slew(moment.stars,rooftop,1.16,0.86)
        moment.breath = Float(max(0,1 - (time - afterglow) / 4.1)) * (afterglow > 0 ? 1 : 0)
        let roles = options.contains(.parts)
        let bass = roles ? feature.bass : feature.low * 0.72
        let guitar = roles ? feature.guitar : feature.mid * 0.59
        let keys = roles ? feature.keys : feature.high * 0.37
        moment.bass = slew(moment.bass,bass,0.086,0.33)
        moment.guitar = slew(moment.guitar,guitar,0.094,0.37)
        moment.keys = slew(moment.keys,keys,0.115,0.42)
        backing = slew(backing,roles && feature.vocal > 0.51 ? feature.vocal : 0,0.17,0.13)
        moment.voice = slew(moment.voice,backing > 0.45 && guitar < 0.46 ? backing : 0,0.08,0.14)
        moment.choir = slew(moment.choir,moment.voice > 0.33 && density < 1.71 ? 1 : 0,1.53,0.86)
        let attack = feature.flux > 0.167 || beat || accent
        if keys > 0.12 && attack && time - lastChord > 0.152 {
            lastChord = time
            moment.fingers = min(1,0.39 + keys)
            moment.keyboardSide *= -1
        }
        if bass > 0.10 && attack && time - lastPluck > 0.157 {
            lastPluck = time
            moment.pluck = min(1,0.35 + bass)
        }
        if guitar > 0.105 && attack && time - lastStrum > 0.126 {
            lastStrum = time
            moment.pick = min(1,0.33 + guitar)
            moment.pickPhase = moment.pickPhase > 0 ? -1 : 1
        }
        moment.strum = slew(moment.strum,moment.pickPhase * min(1,guitar*2.2),0.037,0.037)
        if roles, bass > 0.21, feature.bassHz > 35, feature.pitchConfidence > 0.43 {
            fingering.move(to: feature.bassHz)
            moment.fret = slew(moment.fret,Float(fingering.fret),0.057,0.057)
            moment.string = slew(moment.string,Float(fingering.string),0.028,0.028)
        }
        if roles, guitar > 0.35, feature.pitchHz > 100, feature.pitchConfidence > 0.49 {
            let pitchDelta = 12 * log2(feature.pitchHz / max(1,previousPitch))
            if abs(pitchDelta) > 0.85 || slideOrigin == 0 {
                slideOrigin = feature.pitchHz
                soloLine = 0
            }
            soloLine += delta
            let slide = max(-1.5,min(1.5,12 * log2(feature.pitchHz / slideOrigin)))
            moment.bend = slew(moment.bend,slide,0.03,0.05)
            previousPitch = feature.pitchHz
        } else {
            soloLine = 0
            slideOrigin = 0
            moment.bend *= exp(-delta * 12)
        }
        let pitch = feature.bassHz > 0 ? feature.bassHz : feature.pitchHz
        if roles && pitch > 30 && feature.pitchConfidence > 0.36 {
            let target = unit(log2(pitch / 39) / 2.45)
            if abs(target - moment.pitch) > 0.062 { moment.pitch = slew(moment.pitch,target,0.12,0.13) }
        }
        let inTime = feature.confidence > 0.36 && density > 1.41
        let exposedLine = soloLine > 0.19 && feature.harmonicLayers < 1.61 && guitar > 0.58
        let solo = (!roles || inTime || exposedLine) && guitar > 0.42 && guitar > max(keys,feature.vocal) * 1.22
        moment.lead = slew(moment.lead,solo ? 1 : 0,0.62,0.64)
        if moment.lead > 0.56 || (moment.step > 0 && moment.lead > 0.27) {
            moment.step = unit(moment.step + delta * 2.17)
        } else { moment.step = unit(moment.step - delta * 1.93) }
        let lookAge = Float(time - lastLook)
        moment.look = ramp(0,0.33,lookAge) * (1 - ramp(0.79,1.32,lookAge))
        let cueAge = Float(time - lastCue)
        moment.cueAge = cueAge
        moment.peakAge = Float(time - lastPeak)
        moment.cue = ramp(0,0.24,cueAge) * (1 - ramp(0.7,1.13,cueAge))
        if options.contains(.limbs),time - lastTrick > 9.8,time - lastImpact > 0.42,
           time - lastImpact < 0.9, feature.confidence > 0.62, moment.chapter == .breakdown {
            lastTrick = time
        }
        moment.trick = min(1,Float((time - lastTrick) / 0.39))
        let phaseSpeed = feature.bpm > 0 && feature.confidence > 0.24 ? Float(feature.bpm) / 60 : 0.69
        moment.phrase += delta * phaseSpeed * tau
        moment.feature = feature
        moment.cut = coverage.update(moment,beat: beat,density: density,delta: delta,tracking: options.contains(.tracking))
        return moment
    }
}

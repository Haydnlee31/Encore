import Foundation

enum Chapter: String, Codable, CaseIterable {
    case idle, intimate, groove, rising, peak, breakdown, recovery
}

struct Moment {
    var feature = AudioFeatures()
    var chapter = Chapter.idle
    var cut = Cut()
    var ready: Float = 0
    var force: Float = 0
    var build: Float = 0
    var arena: Float = 0
    var stars: Float = 0
    var harmony: Float = 0
    var beat: Float = 0
    var kick: Float = 0
    var snare: Float = 0
    var bass: Float = 0
    var guitar: Float = 0
    var keys: Float = 0
    var voice: Float = 0
    var pluck: Float = 0
    var pick: Float = 0
    var pickPhase: Float = 0
    var pitch: Float = 0.5
    var lead: Float = 0
    var step: Float = 0
    var handsFree: Float = 0
    var fret: Float = 5
    var string: Float = 1
    var fingers: Float = 0
    var keyboardSide: Float = -1
    var strum: Float = 0
    var bend: Float = 0
    var look: Float = 0
    var cue: Float = 0
    var cueAge: Float = 60
    var peakAge: Float = 60
    var choir: Float = 0
    var trick: Float = 0
    var phrase: Float = 0
    var repeatCount = 0
    var motif: Float = 0
    var signature: Float = 0
    var light: Float = 0
    var breath: Float = 0
    var beatNumber = 0
    var time: Double { feature.time }
}

struct BandFrame {
    var moment = Moment()
    var time: Double = 0
    var clock: Float = 0
    var left = StrikeWindow()
    var right = StrikeWindow()
    var pedal = StrikeWindow()
    var crash: Strike?
    var hat: Strike?
    var nextCrash: Strike?
    var nextHat: Strike?
    var motion: Float = 1
    var gentle: Float = 0
    var overlay = false
    var dwell: Float = 1 / 120

    var hatSeparation: Float {
        let before = Float((nextHat?.contact ?? time+1)-time)
        let age = Float(time - (hat?.contact ?? -9))
        let close = nextHat?.voice == .openHat ? 1 : ramp(0.008,0.10,before)
        let lifting: Float = nextHat?.voice == .openHat ? 1 - ramp(0.008,0.12,before) : 0
        let sustain: Float = hat?.voice == .openHat ? 1 - ramp(0.05,0.44,age) : 0
        return max(lifting,sustain * close)
    }

    func stick(_ hand: Limb) -> StickPose {
        let strokes = hand == .left ? left : right
        return strokes.pose(hand,at: time,clock: clock,ready: moment.ready,dwell: dwell,trick: hand == .right ? moment.trick : 0)
    }
    var pedalPressure: Float { pedal.pressure(at: time,dwell: dwell) }
    var lighting: Lighting {
        Lighting(time: clock,arena: moment.arena,build: moment.build,beat: moment.beat,
                 pulse: moment.force,stars: moment.stars,gentle: gentle,motif: moment.motif,
                 rhythm: Quad(moment.cueAge,moment.phrase,moment.lead,moment.choir),
                 concert: Quad(moment.peakAge,moment.ready,motion,1),
                 timbre: Quad(moment.harmony,moment.signature,Float(moment.repeatCount),moment.keys))
    }
}

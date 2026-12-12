import Foundation
import simd

struct ShowSettings {
    var camera: Shot?
    var reducedMotion = false
    var gentleLighting = false
    var companion = false
    var transparent = false
    var contactStudy = false
    var options = Experiments.standard
    var crowd = 1
}

enum StagePlan {
    static let drums = shift(Vec(-0.51,0.414,-1.317))
    static let bass = shift(Vec(-2.369,0.033,0.236)) * turn(0.151)
    static let guitar = shift(Vec(2.465,0.033,0.085)) * turn(-0.18)
    static let keys = shift(Vec(0.737,0.033,0.958)) * turn(-0.159)
    static let leftAmp = shift(Vec(-3.432,0,-1.232)) * turn(0.394)
    static let rightAmp = shift(Vec(3.387,0,-1.51)) * turn(-0.384)
    static let washer = Vec(0.339,1.562,0.202)
    static let cordEnd = Vec(0.856,0.019,0.596)
    static let braid = Ink(0x337c74,.cord)
}

final class Theater {
    let set = SetBuilder()
    private var house = HouseSeats(density: 1)
    private(set) var lens = Lens()
    private(set) var lighting = Lighting()

    func compose(_ source: BandFrame, settings: ShowSettings, aspect: Float) {
        var frame = source
        frame.motion = settings.reducedMotion ? 0.24 : 1
        frame.gentle = settings.gentleLighting ? 1 : 0
        frame.overlay = settings.contactStudy
        if settings.companion { frame.dwell = 1 / 60 }
        set.reset()
        set.detail = settings.companion ? 0.66 : 1
        let rig = RigPose(frame.moment)
        if !settings.transparent {
            set.garage(frame,rig: rig)
            if rig.city > 0.002 { set.rooftop(frame,rig: rig) }
            if rig.arena > 0.002 {
                let density = max(0,min(settings.companion ? 1 : 2,settings.crowd))
                if density != house.density { house = HouseSeats(density: density) }
                set.arena(frame,rig: rig,house: house,settings: settings)
            }
        }
        set.backline(frame)
        set.group(StagePlan.drums) {
            set.drummer(frame)
        }
        set.group(StagePlan.bass) { set.stringPlayer(frame,bass: true) }
        set.group(StagePlan.guitar) { set.stringPlayer(frame,bass: false) }
        set.group(StagePlan.keys) { set.vocalist(frame) }
        lens = StageCamera.frame(frame,settings: settings,rig: rig,aspect: aspect)
        lighting = frame.lighting
        lighting.concert.w = settings.options.contains(.audience) ? 1 : 0
        lighting.transparent = settings.transparent
    }
}

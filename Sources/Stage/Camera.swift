import Foundation
import simd

extension Lens {
    func towards(_ other: Lens, by amount: Float) -> Lens {
        Lens(eye: blend(eye,other.eye,amount),target: blend(target,other.target,amount),fov: blend(fov,other.fov,amount))
    }

    func fitted(to aspect: Float, minimum: Float) -> Lens {
        var result = self
        if aspect > 0, aspect < minimum {
            let larger = 2*atan(tan(fov/2)*minimum/aspect)
            result.fov = min(1.49,larger)
            if larger > result.fov { result.eye = target + (eye-target)*(tan(larger/2)/tan(result.fov/2)) }
        }
        return result
    }
}

enum StageCamera {
    static func locked(_ shot: Shot) -> Lens {
        switch shot {
        case .house: return Lens(eye: Vec(0,4.122,9.89),target: Vec(0,1.509,-0.22),fov: 0.563)
        case .drums: return Lens(eye: Vec(-1.061,2.692,1.349),target: Vec(-0.541,1.533,-1.245),fov: 0.926)
        case .bass: return Lens(eye: Vec(-1.487,1.827,3.489),target: Vec(-1.978,1.242,0.341),fov: 0.791)
        case .guitar: return Lens(eye: Vec(3.654,1.051,3.137),target: Vec(2.32,1.219,0.19),fov: 0.802)
        case .keys: return Lens(eye: Vec(-0.28,2.294,3.732),target: Vec(1.014,1.435,1.167),fov: 0.896)
        case .audience: return Lens(eye: Vec(1.191,2.073,8.518),target: Vec(0,1.493,0.153),fov: 0.636)
        case .side: return Lens(eye: Vec(-2.135,2.863,0.064),target: Vec(-0.532,1.575,-1.14),fov: 0.811)
        case .shoulder: return Lens(eye: Vec(0.924,3.42,-1.385),target: Vec(-0.51,1.37,-0.868),fov: 0.837)
        }
    }

    static func home(_ frame: BandFrame, rig: RigPose) -> Lens {
        let moment = frame.moment
        let presence = moment.ready * (1-rig.wings)
        let suspense = moment.build*(1-rig.wings)
        let breath = frame.motion*presence*(0.5+0.5*sin(frame.clock*0.654))
        let arc = rig.arena * ramp(0,2.83,moment.peakAge) * frame.motion
        let swing = 1.977*arc*sin((moment.peakAge-1.31)*0.553) + 0.411*rig.city*sin(frame.clock*0.277)
        let altitude = rig.wings*(0.783+rig.city*0.554)
        let sweep = 0.51*arc*sin((moment.peakAge-3.68)*0.578)
        let aim = Vec(-swing*0.011,1.442+rig.wings*0.317+0.093*suspense,-0.22)
        let eye = Vec(swing+0.227*presence*sin(frame.clock*0.418),4.237-altitude+sweep+0.11*breath,9.47+rig.wings*1.092+suspense*0.519-0.18*breath)
        return Lens(eye: eye,target: aim,fov: 0.551+rig.wings*0.044+0.014*suspense)
    }

    static func frame(_ frame: BandFrame, settings: ShowSettings, rig: RigPose, aspect: Float) -> Lens {
        let cut = frame.moment.cut
        let automatic = settings.camera == nil && !settings.companion && !settings.reducedMotion
        if automatic, let ride = cut.ride, !settings.transparent {
            let wide = home(frame,rig: rig).fitted(to: aspect,minimum: 1.628)
            return ride.lens(at: frame.time,home: wide)
        }
        let shot = settings.camera ?? (automatic ? cut.shot : .house)
        let width: Float = shot == .house || shot == .audience ? 1.628 : 1.174
        var lens = locked(shot)
        if automatic {
            let seconds = Float(frame.time-cut.start)
            let slide = ramp(0,5.1,seconds)
            switch shot {
            case .house:
                lens = home(frame,rig: rig)
                if cut.pullout && seconds < 1.64 {
                    lens = locked(.drums).towards(lens,by: ramp(0,1.64,seconds))
                }
            case .drums:
                lens.eye += Vec(-0.227,0.264,0.093)*(1-ramp(0,3.13,seconds))
            case .guitar:
                lens.eye += Vec(-0.378,-0.203,0.292)*slide
            case .bass:
                lens.eye += Vec(-0.286,0.16,0.139)*(1-slide)
            case .keys:
                lens.eye += Vec(0.207,0.179,0.137)*(1-slide)
            case .audience:
                lens.eye.x = blend(-1.951,2.317,slide)
                lens.eye.y += 0.642*sin(.pi*slide)
            case .shoulder:
                lens.eye += Vec(0.311,-0.323,-0.11)*slide
            case .side: break
            }
        } else if shot == .house && settings.companion {
            lens = Lens(eye: Vec(0,4.061,9.422),target: Vec(0,1.388,-0.26),fov: settings.transparent ? 0.49 : 0.563)
        }
        return lens.fitted(to: aspect,minimum: width)
    }
}

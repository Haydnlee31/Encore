import Foundation
import simd

struct FlyBy {
    let start: Double
    let duration: Double
    private(set) var exit: Double?
    private(set) var revealed = false
    private var pull: Double { revealed ? 1.95 : 2.36 }

    init(time: Double, bpm: Double) {
        start = time
        duration = min(4.55,max(3.24,6.76 * 60/bpm))
    }

    mutating func observe(_ moment: Moment) {
        let time = moment.time
        if let exit, time >= exit { return }
        if moment.chapter == .peak {
            revealed = true
            exit = max(start + duration,time)
        } else if exit == nil && (moment.chapter != .rising || time > start + duration + 5.63) {
            exit = max(start + duration + 0.92,time + 0.49)
        }
    }

    func finished(at time: Double) -> Bool {
        guard let exit else { return false }
        return time >= exit + pull
    }

    private struct Key {
        let phase: Float
        let eye: Vec
        let target: Vec
        let fov: Float

        init(_ phase: Float, _ eye: Vec, _ target: Vec, _ fov: Float) {
            self.phase = phase
            self.eye = eye
            self.target = target
            self.fov = fov
        }
    }

    private static let route = [
        Key(0,Vec(-2.963,1.812,-0.838),StagePlan.leftAmp.point(StagePlan.washer),0.633),
        Key(0.112,Vec(-2.851,1.802,-0.724),Vec(-3.042,1.545,-1.175),0.743),
        Key(0.208,Vec(-2.763,1.508,-0.564),Vec(-3.071,1.141,-1.073),0.961),
        Key(0.322,Vec(-2.691,0.702,-0.428),Vec(-2.978,0.223,-0.991),1.09),
        Key(0.402,Vec(-2.682,0.438,-0.247),Vec(-2.789,0.062,-0.636),1.127),
        Key(0.479,Vec(-2.374,0.342,-0.134),Vec(-2.484,0.052,-0.352),1.14),
        Key(0.55,Vec(-1.926,0.333,0.047),Vec(-2.032,0.052,-0.092),1.14),
        Key(0.646,Vec(-1.562,0.255,0.693),Vec(-1.543,0.057,0.068),1.076),
        Key(0.718,Vec(-1.203,0.378,1.187),Vec(-1.389,0.082,0.561),1.108),
        Key(0.802,Vec(-0.924,0.812,1.083),Vec(-0.968,0.697,-0.465),1.044),
        Key(0.902,Vec(-0.847,1.573,0.567),Vec(-0.776,1.431,-0.956),0.979),
        Key(1,Vec(-0.884,2.02,0.713),Vec(-0.603,1.677,-1.173),0.982)
    ]

    private func route(at fraction: Float) -> Lens {
        let path = Self.route
        let end = path.firstIndex { $0.phase > fraction } ?? path.count-1
        let head = path[max(end-2,0)]
        let first = path[end-1]
        let last = path[end]
        let tail = path[min(end+1,path.count-1)]
        let width = last.phase - first.phase
        let amount = unit((fraction-first.phase)/width)
        let departure = end == 1 ? 0 : width/(last.phase - head.phase)
        let arrival = end == path.count-1 ? 0 : width/(tail.phase - first.phase)
        func cubic(_ key: KeyPath<Key,Vec>) -> Vec {
            let begin = first[keyPath: key]
            let final = last[keyPath: key]
            let startSpeed = (final - head[keyPath: key]) * departure
            let endSpeed = (tail[keyPath: key] - begin) * arrival
            let tangent = startSpeed*(1-amount) - endSpeed*amount
            return blend(begin,final,ease(amount)) + tangent*(amount*(1-amount))
        }
        let eye = Self.protect(cubic(\.eye))
        return Lens(eye: eye,target: cubic(\.target),fov: blend(first.fov,last.fov,ease(amount)))
    }

    static let obstacles: [(Vec,Float)] = [
        (Vec(-2.358,1.551,0.24),0.669),(Vec(-2.374,0.804,0.26),0.474),
        (Vec(-2.123,0.197,0.234),0.221),(Vec(0.752,1.569,0.955),0.659),
        (Vec(-0.486,1.825,-1.369),0.695),(Vec(-3.339,0.67,-1.207),0.553)
    ]

    private static func protect(_ point: Vec) -> Vec {
        var eye = point
        for (center,radius) in obstacles {
            let offset = eye-center
            if length_squared(offset) < radius * radius {
                eye = center + normalize(offset) * radius
            }
        }
        eye.y = max(0.176,eye.y)
        return eye
    }

    func lens(at time: Double, home: Lens) -> Lens {
        let position = unit(Float((time-start)/duration))
        var camera = route(at: position)
        let drift = ramp(0,4.6,Float(time - start - duration))
        camera.eye += Vec(0.317,0.35,0.207)*drift
        camera.target += Vec(0.158,-0.106,0.085)*drift
        if let exit {
            let amount = unit(Float((time-exit)/pull))
            let moving = ease(amount)
            camera = camera.towards(home,by: moving)
            camera.eye.y += 0.727*sin(.pi*moving)
        }
        return camera
    }
}

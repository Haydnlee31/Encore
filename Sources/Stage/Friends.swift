import Foundation
import simd

extension BandFrame {
    var attention: Float { (1 - moment.ready) * motion }
    var inhale: Float {
        motion * (0.009 * sin(clock * 2.15) + 0.019 * moment.breath * sin(clock * 5.2))
    }

    func habit(_ offset: Float, every period: Float, hold: Float, seed: Int) -> Float {
        let cycle = floor((clock + offset) / period)
        let age = (clock + offset) - cycle * period - noise(Int(cycle) + seed) * (period - hold - 1.4)
        return ramp(0,0.51,age) * ramp(hold + 1.22,hold + 0.46,age) * attention
    }
}

enum Monitor {
    static let angle: Float = -0.117
    static let center = Vec(0.391,0.091,0.54)
    static let size = Vec(0.717,0.229,0.497)

    static func plant(from rest: Vec, step: Float) -> Vec {
        let target = center + tilt(angle).point(Vec(0,size.y * 0.5 + rest.y,-0.035))
        var point = blend(rest - axisZ * 0.032,target,ramp(0.204,0.91,step))
        point.y = blend(rest.y,target.y + 0.077,ramp(0,0.439,step)) - 0.077 * ramp(0.49,1,step)
        return point
    }
}

extension SetBuilder {
    func boots(_ hips: Vec, stance: Float, step: Float? = nil, trouser: Ink, shoe: Ink) {
        for side: Float in [-1,1] {
            let travel = side > 0 ? step : nil
            let rest = Vec(side * stance,0.108,side > 0 ? 0.045 : -0.04)
            let foot = travel.map { Monitor.plant(from: rest,step: $0) } ?? rest
            let hip = hips + axisX * side * 0.178
            let ankle = foot + axisY*0.086
            let shin = hip - ankle
            let bend = Vec(side * 0.20,0,1)
            let axis = normalize(shin)
            let knee = (hip + ankle) * 0.5 + normalize(bend - dot(bend,axis) * axis) * sqrt(max(0.0006,0.238*0.238 - length_squared(shin)*0.25))
            sculpt(.trouser,(hip+knee)*0.5,trouser,orient(hip-knee),scale: Vec(1,2.5*distance(hip,knee)+0.30,1))
            sculpt(.trouser,(ankle+knee)*0.5,trouser,orient(knee-ankle),scale: Vec(0.94,2.5*distance(ankle,knee)+0.25,0.94))
            ball(knee,Vec(repeating: 0.218),trouser)
            let pitch = Monitor.angle * ramp(0.22,0.78,travel ?? 0)
            group(shift(foot) * tilt(pitch) * turn(0.203 * side)) {
                sculpt(.boot,.zero,shoe)
                sculpt(.sole,.zero,.bone)
                for number in 0..<2 {
                    box(Vec(0,0.051 - Float(number)*0.024,0.117 + Float(number)*0.048),Vec(0.128,0.025,0.036),.bone,0.011,tilt(0.56))
                }
            }
        }
    }

    func eye(_ center: Vec, side: Float, open: Float, size: Float = 1, shine: Ink = .bone) {
        let angle = turn(side * 0.30)
        ball(center,Vec(0.085,0.019 + open * 0.097,0.065) * size,.lens,angle)
        if open > 0.39 {
            ball(center + Vec(-0.012 + side*0.011,0.022 * open,0.032) * size,Vec(repeating: 0.023*size),shine)
            ball(center + Vec(0.014 + side*0.009,-0.019 * open,0.032) * size,Vec(repeating: 0.01*size),shine)
        }
    }

    func whiskers(_ side: Float, depth: Float, ink: Ink) {
        for row: Float in [-1,1] {
            let base = Vec(side*0.384,-0.129 + row*0.03,depth)
            let end = Vec(side*(0.617+0.022*row),-0.16 + row * 0.102,depth-0.068)
            curve(base,base+Vec(side*0.049,0,0.018),end+Vec(-side*0.065,0,0.022),end,0.011,ink,steps: 5)
        }
    }

    func cat(_ frame: BandFrame, fur: Ink, tune: Float) {
        let moment = frame.moment
        let time = frame.clock
        let slowBlink = frame.habit(2.14,every: 11.41,hold: 0.67,seed: 43)
        let opening = blink(time,phase: 1.9) * (1 - slowBlink)
        let tips = Ink(0xa7dee1,.plush)
        sculpt(.catHead,.zero,fur,accent: 0xfdf2d9)
        for side: Float in [-1,1] {
            let twitch = frame.habit(2.39,every: 6.42,hold: 0.1,seed: 102)
            group(shift(Vec(side * 0.323,0.296,-0.042)) * roll(-side * (0.12 + 0.17*twitch)) * turn(side < 0 ? .pi : 0)) {
                sculpt(.catEar,.zero,fur)
                sculpt(.catEar,Vec(0.014,0.028,side*0.064),Ink(0xe89e91,.velvet),scale: Vec(0.72,0.74,0.72))
            }
            ball(Vec(side * 0.204,0.022,0.405),Vec(0.108,0.015 + opening*0.123,0.044),Ink(0x74d1bf,.glass),turn(side*0.31))
            eye(Vec(side * 0.204,0.022,0.418),side: side,open: opening,shine: Ink(0xcdffef,.bulb,1.24))
            ball(Vec(side*0.199,0.17 + moment.look * 0.018,0.383),Vec(0.118,0.035,0.045),tips,turn(0.26*side)*roll(side*(0.13 - tune*0.34)))
            ball(Vec(side*0.302,-0.115,0.392),Vec(0.117,0.046,0.041),Ink(0xf89b83,.plush),turn(side*0.53))
            group(shift(Vec(side*0.216,0.019,0.464)) * turn(side*0.15)) {
                put(.hoop,.zero,Vec(0.317,0.026,0.303),.brass,tilt(.pi/2))
                ball(Vec(side*0.157,0.036,0.001),Vec(0.048,0.046,0.043),.brass)
            }
            curve(Vec(side*0.369,0.055,0.44),Vec(side*0.566,0.049,0.402),Vec(side*0.591,0.102,0.043),Vec(side*0.497,0.099,-0.051),0.023,.brass,steps: 11)
            whiskers(side,depth: 0.332,ink: tips)
            curve(Vec(0,-0.079,0.46),Vec(side*0.002,-0.131,0.46),Vec(side*0.06,-0.15,0.452),Vec(side*0.092,-0.107,0.444),0.014,.ink,steps: 7)
        }
        curve(Vec(-0.061,0.019,0.483),Vec(-0.04,0.059,0.49),Vec(0.04,0.059,0.49),Vec(0.061,0.019,0.483),0.021,.brass,steps: 7)
        ball(Vec(0,-0.055,0.451),Vec(0.095,0.065,0.056),Ink(0xc26d60,.vinyl))
    }

    func fox(_ frame: BandFrame, fur: Ink, cream: Ink, accent: Ink) {
        let moment = frame.moment
        let motion = frame.motion
        let time = frame.clock
        let opening = blink(time,phase: 3.08) * (1 - ramp(0.65,0.91,moment.lead)*0.86)
        sculpt(.foxHead,.zero,fur,accent: 0xffe8c5)
        for side: Float in [-1,1] {
            let flop = motion * (0.044*sin(time * 4.1) + 0.08*moment.snare)
            group(shift(Vec(side*0.33,0.278,-0.038)) * roll(-0.24*side + flop) * turn(side < 0 ? .pi : 0)) {
                sculpt(.foxEar,.zero,fur,accent: 0x50303b)
                sculpt(.foxEar,Vec(0.002,0.047,side*0.061),cream,scale: Vec(0.66,0.68,0.72))
            }
            eye(Vec(side*0.206,0.019,0.38),side: side,open: opening,size: 1.072)
            let arch = side * (0.31 + moment.guitar*0.26) - 0.15
            ball(Vec(side*0.216,0.121 + side*0.016,0.377),Vec(0.137,0.036,0.039),Ink(0x57303a,.velvet),turn(side*0.40)*roll(arch))
            ball(Vec(side*0.353,-0.088,0.36),Vec(0.122,0.049,0.043),Ink(0xf59c75,.plush),turn(side*0.46))
            for spot in 0..<3 {
                let spotX = Float(spot-1)
                ball(Vec(side * (0.36+spotX*0.04),-0.112 + abs(spotX)*0.021,0.383 - spotX*0.019),Vec(repeating: 0.016),Ink(0x8a4142))
            }
        }
        ball(Vec(0,-0.113,0.408),Vec(0.326,0.23,0.147),cream)
        ball(Vec(0,-0.057,0.478),Vec(0.128,0.079,0.063),.lens)
        curve(Vec(-0.059,-0.14,0.485),Vec(-0.01,-0.177,0.481),Vec(0.094,-0.17,0.479),Vec(0.119,-0.117,0.464),0.014,.ink,steps: 8)
        let flutter = motion*(moment.pick * 0.163 + sin(time*2.91)*0.033)
        sculpt(.forelock,Vec(0.129,0.31,0.292),Ink(0xf9a640,.plush),roll(-0.46+flutter))
        sculpt(.forelock,Vec(-0.062,0.313,0.315),Ink(0xff9837,.plush),roll(-0.175+flutter),scale: Vec(1.11,1.16,1.08))
        put(.ring,Vec(0.516,0.258,0.041),Vec(0.142,0.033,0.142),.brass,tilt(.pi/2))
        put(.star,Vec(0.535,0.15,0.057),Vec(0.107,0.107,0.033),accent,roll(flutter))
    }
}

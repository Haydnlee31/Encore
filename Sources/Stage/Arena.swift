import Foundation
import simd

struct HouseSeats {
    let density: Int
    var seats: [Instance] = []
    var rearCount = 0

    init(density: Int) {
        self.density = density
        guard density > 0 else { return }
        let separation: Float = density < 2 ? 0.319 : 0.219
        let rows = 45
        for row in 0..<rows {
            let radius = Self.radius(row)
            let count = Int(.pi * radius / separation)
            let seed = 323*row + 41
            for position in 0...count {
                let theta = .pi*((Float(position)+noise(seed+position)*0.44)/Float(count) - 0.5)
                let height = Self.height(row) + 0.042*noise(seed+position*7)
                let center = Vec((radius+1.342)*sin(theta),height,-radius*cos(theta)-0.588)
                if abs(center.x) < 6.56 && center.z > -3.706 { continue }
                let delay = Float(row)*0.023 + 0.054*abs(theta) + 0.119*noise(seed+position*5)
                seat(center,seed: seed+position,delay: delay,rail: false)
            }
        }
        rearCount = seats.count
        for row in 0...4 {
            for position in -23...23 {
                let index = position + row*61 + 777
                let across = 0.323*Float(position) + 0.13*noise(index)
                let height = -0.24 + noise(index+1)*0.134 - 0.03*Float(row)
                let point = Vec(across,height,3.127 + Float(row)*0.345 - abs(across)*0.068)
                seat(point,seed: index,delay: noise(index)*0.13+0.025*Float(row),rail: true)
            }
        }
    }

    static func radius(_ row: Int) -> Float { 5.655 + 0.382*Float(row) }
    static func height(_ row: Int) -> Float { -0.287 + 0.146*Float(row) + 0.367*Float(row/8) }

    private mutating func seat(_ point: Vec, seed: Int, delay: Float, rail: Bool) {
        let random = noise(seed*31+342)
        let sector = 0.24*sin(point.x * 0.614 + point.y*1.72) + 0.27*cos(point.z*1.32) + (noise(seed+253)-0.5)
        let hue: Int
        switch sector {
        case ..<(-0.52): hue = 0xffae4d
        case ..<(-0.19): hue = 0xff598f
        case ..<0.07: hue = 0xca92ff
        case ..<0.28: hue = 0x77aaff
        case ..<0.62: hue = 0x27ecff
        default: hue = 0xffe7ba
        }
        let scale = (density > 1 && !rail ? 0.85 : 1) * (0.90 + 0.23*noise(seed+424))
        let size = Vec(0.45,0.732,1)*scale
        let light = Ink(hue,.bulb,0.36+noise(seed+7)*1.88)
        seats.append(Instance(model: shift(point)*resize(size),color: light.color,surface: Quad(0,delay,random,rail ? 1 : 0)))
    }
}

extension SetBuilder {
    func beam(_ from: Vec, _ to: Vec, start: Float, end: Float, ink: Ink) {
        guard ink.color.w > 0.0002 else { return }
        let source = space.point(from)
        let target = space.point(to)
        let matrix = Transform(Quad(source,1),Quad(target,1),Quad(start,end,0,0),Quad.zero)
        batches[Mesh.beam.rawValue].append(Instance(model: matrix,color: ink.color,surface: .zero))
    }

    func spark(_ position: Vec, width: Float, ink: Ink, mode: Float = 1, phase: Float = 0) {
        let matrix = shift(space.point(position)) * resize(Vec(width,width,1))
        batches[Mesh.fleck.rawValue].append(Instance(model: matrix,color: ink.color,surface: Quad(mode,0,phase,0)))
    }

    func arena(_ frame: BandFrame, rig: RigPose, house: HouseSeats, settings: ShowSettings) {
        let moment = frame.moment
        let progress = rig.arena
        let movement = frame.motion
        let light = (1 - frame.gentle*0.71) * ramp(0.06,0.82,progress)
        let dance = frame.motion * (frame.clock * 0.31 + moment.phrase * 0.036)
        let face = tilt(.pi/2)
        let wave = settings.options.contains(.audience)
        if !house.seats.isEmpty {
            let rail = !settings.companion
            let end = rail ? house.seats.count : house.rearCount
            batches[Mesh.ticket.rawValue].append(contentsOf: house.seats[..<end])
        }
        for row in stride(from: 7,through: 39,by: 8) {
            let radius = HouseSeats.radius(row)+0.214
            let height = HouseSeats.height(row) + 0.134
            let ink = Ink(row%3 == 0 ? 0xf53898 : 0x499bff,.bulb,light*0.94)
            var last = Vec(-radius-1.34,height,-0.588)
            for segment in 1...30 {
                let angle = Float(segment)*(.pi/30)-(.pi/2)
                let next = Vec((radius+1.34)*sin(angle),height,-radius*cos(angle)-0.588)
                let axis = next-last
                let back = (last+next)*0.5 - Vec(0,0.15,0)
                box(back,Vec(length(axis)+0.05,0.261,0.092),Ink(0x181830,.vinyl),0,turn(atan2(-axis.z,axis.x)))
                rod(last,next,0.087,.ink)
                rod(last+axisY*0.067,next+axisY*0.067,0.043,ink)
                last = next
            }
        }
        for side: Float in [-1,1] {
            let stage = Vec(side*4.343,-0.188,-0.634)
            group(shift(stage)*roll(side*(rig.unfold-1)*1.57)) {
                box(Vec(side*0.858,0,0),Vec(1.789,0.235,5.323),Ink(0x242339,.metal),0.051)
                box(Vec(side*0.914,0.069,2.667),Vec(1.632,0.051,0.03),Ink(0x6cdcff,.bulb,light*3.16))
                for panel in 0...3 {
                    let depth = 1.94-Float(panel)*1.23
                    box(Vec(side*0.892,0.126,depth),Vec(1.539,0.047,1.174),Ink(0x232236,.speaker),0.018)
                    for lane: Float in [-1,1] {
                        box(Vec(side*(0.892+lane*0.741),0.155,depth),Vec(0.018,0.014,1.04),Ink(side > 0 ? 0xff4e87 : 0x51ebff,.bulb,light*2.01))
                    }
                }
            }
            let sideColor = side > 0 ? 0xff487d : 0x41dcff
            let second = side < 0 ? 0xffbd62 : 0xbd8dff
            let pillar = Vec(side*4.774,-4.773*(1-rig.hoist)-0.083,-2.453)
            group(shift(pillar)) {
                truss(4.682)
                let bar = 3.941 + 0.531*rig.hoist - pillar.y
                group(shift(Vec(0,bar,-0.389)) * roll(side*Float.pi/2)) { truss(4.78) }
                for index in 0...4 {
                    let offset = Float(index)
                    let center = Vec(-side*0.49,4.317-offset*0.362,-0.102+offset*0.071)
                    group(shift(center) * turn(-side*0.33) * tilt(offset*0.082)) {
                        box(.zero,Vec(0.643,0.352,0.423),.rubber,0.043)
                        box(Vec(0,0,0.219),Vec(0.553,0.25,0.018),Ink(0x373147,.speaker),0.008)
                        box(Vec(side*0.218,-0.058,0.241),Vec(0.038,0.015,0.016),Ink(sideColor,.bulb,light))
                    }
                    let node = Vec(0,4.326-offset*0.886,0.226)
                    can(node,0.339,0.159,.ink,face)
                    can(node+axisZ*0.09,0.25,0.034,Ink(index%2==0 ? sideColor : second,.bulb,light*3.2),face)
                }
                rod(Vec(-side*0.287,4.567,-0.139),Vec(-side*0.287,4.567,0.11),0.068,.steel)
                rod(Vec(0,4.567,0),Vec(-side*0.718,4.567,0),0.068,.steel)
            }
            for index in 0...2 {
                let phase = Float(index) + 0.54*side
                let hue = index == 1 ? second : sideColor
                let origin = Vec(side*(1.674+Float(index)*1.147),4.284 - 0.516*(1-rig.hoist),-3.017)
                let aim = Vec(side*(0.96+sin(dance+phase)*2.23*movement),0.07,-0.302+cos(dance+phase)*1.773*movement)
                if rig.hoist > 0 {
                    let stem = Vec(origin.x,4.596-0.516*(1-rig.hoist),-2.736)
                    rod(stem,origin,0.067,.steel)
                    movingHead(origin,aim: aim,color: hue,power: light,spread: 1.166)
                }
                let source = Vec(side*(0.535+Float(index)*1.321),0.193,-2.863)
                let overhead = Vec(side*(3.177+Float(index)*2.814+sin(dance*1.67+phase)*2.46*movement),7.477,-5.24)
                movingHead(source,aim: overhead,color: hue,power: light,spread: 1.39)
            }
            for index in 0..<9 {
                let spacing = (Float(index)+0.49)/9
                let phase = 0.5 + 0.5*sin(spacing*9.8 + moment.phrase*0.274)
                let color = index%3 == 0 ? second : sideColor
                let center = Vec(side*(0.196+spacing*4.061),-0.19,2.244)
                box(center,Vec(0.346,0.044,0.023),Ink(color,.bulb,light*(0.31+phase*2.91)),0.011)
            }
        }
        if wave, moment.peakAge < 7.7 && light > 0.005 && movement > 0.5 {
            for index in 0..<(detail > 0.7 ? 148 : 48) {
                let start = 0.27 + noise(index)*1.414
                let age = Float(moment.peakAge)-start
                let flight = 3.21+noise(index+74)*2.361
                guard age > 0 && age < flight else { continue }
                let progress = age/flight
                let direction: Float = index%2 == 0 ? -1 : 1
                let across = direction*(4.35-progress*(3.89+noise(index+49)*5.347)) + sin(age*3.826)*0.236
                let rise = 0.216 + 4.285*pow(progress,0.76)*(1-progress)*(2.19 + noise(index+104)*1.45)
                let depth = -2.678+noise(index+2)*1.287 + 0.28*sin(age*1.17)
                let size = (0.043 + noise(index+49)*0.061)*ramp(1,0.79,progress)
                let hue = [0xffde73,0xfb5c81,0x74eced,0xfff5df][index%4]
                if size > 0.003 {
                    box(Vec(across,rise,depth),Vec(size*0.543,size,0.009),Ink(hue,.bulb,light*1.461),0,turn(age*4.66+Float(index))*roll(age*4.321))
                }
            }
        }
    }

    private func truss(_ height: Float) {
        for side: Float in [-1,1] {
            rod(Vec(side*0.15,0,0),Vec(side*0.15,height,0),0.046,.steel)
        }
        for index in 0..<14 {
            let start = Float(index)*height/14
            let end = Float(index+1)*height/14
            let edge: Float = index%2 == 0 ? 0.15 : -0.15
            rod(Vec(edge,start,0),Vec(-edge,end,0),0.036,.chrome)
        }
    }

    private func movingHead(_ source: Vec, aim: Vec, color: Int, power: Float, spread: Float) {
        let normal = normalize(aim-source)
        let angle = orient(normal)
        can(source,0.307,0.247,.steel,angle)
        can(source+normal*0.127,0.252,0.034,Ink(color,.bulb,power*5.44),angle)
        beam(source+normal*0.144,aim,start: 0.099,end: spread,ink: Ink(color,.bulb,0.558*power))
    }
}

import Foundation
import simd

extension SetBuilder {
    func rooftop(_ frame: BandFrame, rig: RigPose) {
        let fade = ramp(0.03,0.68,rig.city)
        let light = fade * (1-0.45*frame.gentle)
        let clock = frame.clock * frame.motion
        let harmony = frame.moment.harmony
        for index in 0..<(detail > 0.7 ? 430 : 192) {
            let seed = noise(index+417)
            let origin = Vec(-3.207+noise(index+59)*1.644-0.822,1.93+noise(index*67)*1.316,-2.884)
            let delay = noise(index+34)*0.361
            let spread = ramp(delay,delay+0.61,rig.city)
            let angle = noise(index+843)*3.422-1.711
            let depth = 14.0 + noise(index+71) * 22.17
            let height = 0.64 + noise(index+515)*9.63 + 0.317*sin(seed*3.14 + 0.34*clock)
            let target = Vec(sin(angle)*depth,height,-4.42-cos(angle)*depth)
            var point = blend(origin,target,spread)
            point.y += spread*(1-spread)*(5.64+3.11*seed)
            let glow = (ramp(0,0.106,rig.city) * (0.12+1.01*seed) + 1.42*spread) * (1-frame.gentle*0.61)
            let width = (0.021+0.042*seed+pow(seed,16)*0.068)*(1.0+3.44*spread)
            spark(point,width: width,ink: Ink(index%4 == 0 ? 0x86faff : 0xffe2ac,.bulb,glow),mode: seed > 0.77 ? 2 : 1,phase: seed)
        }
        group(shift(Vec(0,-13.39*(1-fade),0))) {
            ball(Vec(-6.32,3.335,-12.821),Vec(repeating: 2.832),Ink(0xffda98,.lunar))
            for ring in 0...2 {
                let radius: Float = [11.93,17.26,25.02][ring]
                let count = [38,53,67][ring]
                for index in 0...count {
                    let seed = index+ring*135
                    let angle = (Float(index)/Float(count) - 0.5)*3.79
                    let side = sin(angle)
                    let center = radius + 0.271 + 1.016*noise(seed*71+33)
                    var height = -3.48 + Float(ring)*0.746 + noise(seed+9)*3.25 + 2.56*abs(side)
                    if ring == 2 { height += 2.39*noise(seed+117) }
                    let skyline = Vec(side*center,height,-2.9-cos(angle)*center)
                    let width = (0.65+noise(seed+435)*0.91) * (1.0 + 0.19*Float(ring))
                    let level = Float(seed%4) * 0.973 + 0.64
                    let power = light * (0.026 + 0.82*ramp(level-0.56,level+0.58,harmony))
                    group(shift(skyline)*turn(-angle*0.85-0.224)) {
                        district(seed: seed,near: ring == 0,width: width,power: power)
                    }
                }
            }
            skyLine(clock: clock,light: light)
            for side: Float in [-1,1] {
                for index in 0..<4 {
                    let seed = index + (side == 1 ? 42 : 17)
                    let height = noise(seed+4)*2.81 - 0.537 + 0.24*sin(clock*0.37+Float(seed))
                    let center = Vec(side*(6.77 + 1.935*Float(index)),height,-5.58-1.561*noise(seed*7))
                    let scale = 0.661 + 0.381*noise(seed*13)
                    group(shift(center)*turn(-side*0.59)*resize(Vec(repeating: scale))) { floatingHouse(seed: seed,light: light) }
                }
            }
            let angle = 0.597*sin(clock*0.128+1.39)+0.387
            let position = Vec(sin(angle)*13.262,3.07 + 0.191*sin(clock*0.62),-10.1 - cos(angle)*1.14)
            group(shift(position)*roll(0.077*sin(clock*0.619))) { airship(light: light,clock: clock) }
        }
        for side: Float in [-1,1] {
            let balcony = Vec(side*4.282,-1.017*(1-rig.hoist),-0.62)
            group(shift(balcony)) {
                rod(Vec(0,0.831,-2.399),Vec(0,0.831,2.636),0.098,.brass)
                for index in 0...7 {
                    let depth = -2.38 + Float(index)*0.71
                    rod(Vec(0,0,depth),Vec(0,0.832,depth),0.047,.steel)
                    ball(Vec(0,0.886,depth),Vec(repeating: 0.084),Ink(0xffcf82,.bulb,light*1.66))
                }
            }
            for index in 0...3 {
                let along = Float(index)/3
                let depth: Float = -3.172
                let hook = Vec(side*(4.971 + 0.658*Float(index)),4.056+rig.hoist*0.694,depth)
                let drop = (1.038 - 0.351*along + noise(index)*0.248)*rig.hoist
                if drop > 0.016 {
                    group(shift(hook) * roll(0.131*sin(clock*0.92 + along*3.147 + side))) {
                        rod(.zero,Vec(0,-drop,0),0.021,.ink)
                        let center = Vec(0,-drop,0)
                        let size = 0.302*rig.hoist
                        ball(center,Vec(size,1.32*size,size),Ink(index%2 == 0 ? 0xff876e : 0xffc965,.paper,2.053*light))
                        for vertical: Float in [-1,1] { can(center+axisY*(vertical*size*0.582),0.52*size,0.09*size,.brass) }
                        rod(center-axisY*size*0.637,center-axisY*size*1.12,0.071*size,Ink(0xec3b4e,.velvet))
                    }
                }
            }
        }
    }

    private func district(seed: Int, near: Bool, width: Float, power: Float) {
        let shade = [0x2e407e,0x254779,0x663f79,0x385785,0x3d5581][seed%5]
        let height = 7.24 + noise(seed*9)*4.6
        let walls = Ink(shade,.district,power)
        put(.box,-axisY*(height*0.5),Vec(width,height,width*0.744),walls,tag: Float(seed+1))
        if near || seed%6 == 1 {
            box(Vec(0,0.078,0),Vec(width*1.058,0.133,width*0.87),Ink(0x282e5c,.paint),0.034)
            let cap = Ink(0x4e4c7f,.aged)
            switch seed%5 {
            case 0:
                put(.point,Vec(0,0.657,0),Vec(width,1.146,width),cap)
                can(Vec(0,1.211,0),0.053,0.773,.steel)
                ball(Vec(0,1.638,0),Vec(repeating: 0.144),Ink(0xff687c,.bulb,2.012*power))
            case 1,3:
                can(Vec(0,0.398,0),width*0.58,0.473,cap)
                put(.dome,Vec(0,0.611,0),Vec(width*0.58,0.331,width*0.58),.brass)
            default:
                box(Vec(-0.092,0.247,0),Vec(width*0.567,0.438,width*0.514),cap)
                can(Vec(0,0.641,0),0.039,1.182,.steel)
                box(Vec(0,1.048,0),Vec(0.373,0.039,0.039),.steel)
            }
        }
    }

    private func floatingHouse(seed: Int, light: Float) {
        let trim = Ink(0x35385d,.paint)
        let lit = Ink(0xffab67,.bulb,1.92*light)
        can(.zero,1.587,0.341,trim)
        can(Vec(0,0.126,0),1.596,0.049,lit)
        put(.point,Vec(0,-0.635,0),Vec(1.389,0.953,1.389),Ink(0x332c58),tilt(.pi))
        let color = [0xef765c,0xaa6bbc,0x5b8fa3,0xd18c42][seed%4]
        box(Vec(0,0.534,0),Vec(0.861,0.782,0.914),Ink(color,.wood),0.052)
        for side: Float in [-1,1] {
            let edge = Vec(0.286*side,1.109,0)
            box(edge,Vec(0.724,0.119,1.129),trim,0.027,roll(-side*0.66))
            box(Vec(0.223*side,0.507,0.474),Vec(0.213,0.326,0.051),lit,0.024)
            box(Vec(0.223*side,0.539,0.508),Vec(0.226,0.033,0.027),trim)
        }
        ball(Vec(0,0.872,0.345),Vec(0.861,0.816,0.22),Ink(color,.wood))
        ball(Vec(0,0.927,0.455),Vec(0.164,0.164,0.032),lit)
        box(Vec(0.288,1.249,-0.271),Vec(0.149,0.634,0.178),trim)
        ball(Vec(-0.479,0.418,0.362),Vec(0.352,0.629,0.311),Ink(0x297d72,.velvet))
    }

    private func skyLine(clock: Float, light: Float) {
        func rail(_ offset: Float) -> Vec {
            Vec(offset,-0.372 + offset*0.073 + 0.412*cos(offset*0.317),-10.49+0.018*offset*offset)
        }
        let carriage = Ink(0x795064,.paint)
        let lamps = Ink(0xffc575,.bulb,light*2.67)
        for index in -18..<18 {
            let point = rail(Float(index))
            let next = rail(Float(index+1))
            rod(point,next,0.193,Ink(0x2b304e))
            rod(point+axisZ*0.107,next+axisZ*0.107,0.037,lamps)
            if index%3 == 0 { rod(point,point-axisY*9.337,0.269,.steel) }
        }
        for index in 0...4 {
            let progress = (clock * 1.693).truncatingRemainder(dividingBy: 42) - 16.57 - Float(index)*1.033
            guard abs(progress) < 18 else { continue }
            let point = rail(progress)
            let ahead = rail(progress+0.166)-point
            group(shift(point+axisY*0.302)*turn(-atan2(ahead.z,ahead.x))*roll(atan2(ahead.y,ahead.x))) {
                box(.zero,Vec(0.977,0.45,0.386),carriage,0.083)
                box(Vec(0,0.208,0),Vec(0.941,0.052,0.362),.brass,0.023)
                for number in -2...2 { box(Vec(Float(number)*0.159,0.012,0.194),Vec(0.116,0.157,0.016),lamps,0.007) }
                if index == 0 { ball(Vec(0.496,-0.03,0.053),Vec(repeating: 0.136),Ink(0xffef9b,.bulb,light*5.9)) }
            }
        }
    }

    private func airship(light: Float, clock: Float) {
        let silk = Ink(0xeb7d55,.velvet,0.331*light)
        let fin = Ink(0xb54943,.printed)
        ball(.zero,Vec(1.768,0.788,0.781),silk)
        for index in -1...1 {
            let size: Float = index == 0 ? 0.814 : 0.767
            put(.hoop,axisX*(Float(index)*0.313),Vec(size,0.113,size),.brass,roll(1.571))
        }
        let glow = Ink(0xffdf7a,.bulb,light*2.61)
        put(.star,axisZ*0.399,Vec(0.342,0.342,0.027),glow,roll(0.31))
        for side: Float in [-1,1] {
            ball(Vec(-0.741,side*0.238,0),Vec(0.511,0.217,0.147),fin,roll(-side*0.673))
            rod(Vec(side*0.362,-0.318,0),Vec(side*0.22,-0.573,0),0.037,.steel)
        }
        box(Vec(0,-0.631,0),Vec(0.612,0.242,0.295),.walnut,0.084)
        for index in -1...1 { ball(Vec(0.144*Float(index),-0.591,0.149),Vec(0.084,0.084,0.041),glow) }
        ball(Vec(-0.927,0,0),Vec(0.063,0.61,0.093),.brass,tilt(clock*5.311))
    }
}

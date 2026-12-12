import Foundation
import simd

extension SetBuilder {
    func backline(_ frame: BandFrame) {
        let planks = [0x965237,0xad5f3d,0x834027,0x9a5234,0xab5942,0x995033,0xa86347]
        box(Vec(0,-0.169,-0.57),Vec(8.824,0.273,5.61),Ink(0x3e2731,.leather),0.083)
        box(Vec(0,-0.283,-0.57),Vec(8.66,0.12,5.48),.rubber,0.058)
        box(Vec(0,-0.111,2.232),Vec(8.68,0.029,0.02),.brass,0.009)
        for index in 0..<18 {
            let depth = Float(index) * 0.306 - 3.17
            let start: Float = -4.377
            let edge = noise(index+155) * 5.52 - 2.76
            for side: Float in [-1,1] {
                let across = side > 0 ? -start : start
                let color = planks[(index*3 + (side > 0 ? 1 : 3))%planks.count]
                box(Vec((across+edge)/2,-0.043,depth),Vec(abs(across-edge)-0.013,0.086,0.302),Ink(color,.wood),0.013)
                if detail > 0.79 {
                    can(Vec(across-side*0.14,-0.001,depth),0.029,0.006,.brass)
                    can(Vec(edge+side*0.101,-0.001,depth),0.021,0.006,.steel)
                }
            }
        }
        box(Vec(0,0.015,0.196),Vec(6.976,0.036,3.565),Ink(0x8d3233,.rug),0.016)
        if detail > 0.72 {
            for side: Float in [-1,1] {
                for index in 0..<58 {
                    let cord = 0.096 + 0.054*noise(index+118)
                    let base = Vec(side*3.47,0.012,-1.501+Float(index)*0.059)
                    rod(base,base+Vec(side*cord,-0.002,(noise(index+3)-0.5)*0.06),0.023,Ink(0xd39a68,.velvet))
                }
            }
        }
        group(StagePlan.drums) {
            box(Vec(0,-0.066,0),Vec(3.209,0.134,2.23),Ink(0x86422b,.wood),0.041)
            box(Vec(0,-0.256,0),Vec(3.261,0.259,2.297),Ink(0x302732,.vinyl),0.039)
            for side: Float in [-1,1] {
                box(Vec(side*1.54,-0.255,1.106),Vec(0.193,0.249,0.137),.steel,0.032)
                for end: Float in [-1,1] {
                    can(Vec(side*1.52,-0.252+end*0.064,1.177),0.026,0.012,.brass,tilt(.pi/2))
                }
                box(Vec(side*1.03,-0.249,1.161),Vec(0.218,0.131,0.028),.steel,0.013)
                box(Vec(side*1.03,-0.249,1.178),Vec(0.163,0.076,0.021),.rubber,0.009)
            }
            let glow = (0.32 + frame.moment.arena*1.66) * (1.0 - frame.gentle*0.73)
            box(Vec(0,-0.129,1.151),Vec(2.877,0.019,0.018),Ink(0xffaf52,.bulb,glow),0.007)
        }
        group(StagePlan.leftAmp) { amp(frame,bass: true) }
        group(StagePlan.rightAmp) { amp(frame,bass: false) }
        patchBay(frame)
    }

    private func amp(_ frame: BandFrame, bass: Bool) {
        let shell = Ink(bass ? 0x33505b : 0x512f37,.aged)
        let front = Ink(bass ? 0x53505d : 0x7b5941,.speaker)
        let rail = Ink(bass ? 0xb9a482 : 0xf2b870,.metal)
        let moment = frame.moment
        let kick = frame.pedal.impulse(frame.time,10)
        let bounce = frame.motion*kick
        let sign: Float = bass ? 1 : -1
        box(Vec(0,0.626,0),Vec(1.189,1.163,0.746),shell,0.081)
        box(Vec(0,0.63,0.341),Vec(1.073,1.035,0.091),rail,0.041)
        box(Vec(0,0.63,0.376),Vec(1.006,0.994,0.037),front,0.018)
        let face = tilt(.pi/2)
        if bass {
            for index in 0...3 {
                let center = Vec(index%2 == 0 ? -0.239 : 0.239,index < 2 ? 0.371 : 0.862,0.392)
                can(center,0.444,0.017,.rubber,face)
                put(.ring,center+axisZ*0.014,Vec(0.421,0.055,0.421),Ink(0x393340,.vinyl),face)
                can(center+axisZ*(0.014 + 0.023*bounce),0.337,0.032,Ink(0x302933,.speaker),face)
                ball(center+axisZ*(0.032 + 0.025*bounce),Vec(0.129,0.129,0.083),.rubber)
            }
        }
        for side: Float in [-1,1] {
            for back: Float in [-1,1] {
                can(Vec(0.423*side,0.038,0.257*back),0.119,0.077,.rubber)
            }
            for top: Float in [-1,1] {
                let corner = Vec(side*0.513,0.63+0.502*top,0.331)
                box(corner,Vec(0.18,0.178,0.122),Ink(0x756052,.aged),0.042)
                can(corner+axisZ*0.062,0.034,0.025,.brass,face)
                if detail > 0.72 {
                    rod(corner+Vec(0.024,-0.052,0.064),corner+Vec(0.05,-0.027,0.064),0.009,.chrome)
                    rod(corner+Vec(0.029,-0.056,0.064),corner+Vec(0.044,-0.045,0.064),0.004,.chrome)
                }
            }
        }
        let plate = Vec(0,0.976,0.454)
        box(plate,Vec(0.449,0.123,0.027),.ink,0.013)
        put(.star,plate+axisZ*0.015,Vec(0.093,0.093,0.016),rail)
        for side: Float in [-1,1] {
            for row: Float in [-1,1] {
                box(plate+Vec(side*0.132,row*0.014,0.021),Vec(0.111+row*0.025,0.011,0.011),rail)
            }
        }
        box(Vec(0,1.375,0.003),Vec(1.083,0.349,0.619),shell,0.063)
        box(Vec(0,1.362,0.31),Vec(0.977,0.208,0.023),rail,0.009)
        for index in 0...5 {
            let knob = Vec(-sign*(0.138-Float(index)*0.101),1.358,0.344)
            can(knob,0.069,0.059,.rubber,face)
            rod(knob+axisZ*0.032,knob+Vec(0.049*noise(index)-0.026,0.022,0.032),0.009,.bone)
        }
        let gauge = Vec(-sign*0.318,1.368,0.32)
        box(gauge,Vec(0.176,0.136,0.035),.rubber,0.017)
        box(gauge+axisZ*0.019,Vec(0.139,0.088,0.019),Ink(0xffd779,.bulb,0.41+moment.light*1.11),0.007)
        let meter = gauge+Vec(0,-0.038,0.036)
        rod(meter,meter+Vec(-0.044+0.069*moment.force,0.063,0),0.013,.ink)
        ball(Vec(0.446*sign,1.359,0.352),Vec(0.052,0.052,0.053),Ink(0xff4620,.bulb,0.078+moment.light*3.3))
        for side: Float in [-1,1] {
            box(Vec(side*0.182,1.574,-0.029),Vec(0.071,0.067,0.108),.chrome,0.019)
        }
        box(Vec(0,1.612,-0.029),Vec(0.382,0.055,0.085),.rubber,0.019)
        if bass {
            let age = Float(max(0,frame.time - (frame.pedal.previous?.contact ?? -10)))
            let clatter = bounce * sin(61*age)
            let washer = StagePlan.washer + Vec(0.029*clatter,0.074*abs(clatter),0.017*clatter)
            group(shift(washer) * roll(0.98*clatter) * tilt(-0.73*clatter)) {
                put(.ring,.zero,Vec(0.165,0.028,0.165),.chrome)
                put(.ring,.zero,Vec(0.128,0.031,0.128),.chrome)
                put(.ring,.zero,Vec(0.101,0.032,0.101),.brass)
            }
        } else {
            group(shift(Vec(-0.354,1.572,0.116)) * turn(0.24)) {
                let tape = Ink(0xda734c,.printed)
                box(.zero,Vec(0.262,0.045,0.16),tape,0.016)
                box(Vec(0,0.024,0),Vec(0.223,0.01,0.092),.bone)
                for side: Float in [-1,1] { can(Vec(0.056*side,0.03,0),0.039,0.012,.ink) }
            }
        }
    }

    private func patchBay(_ frame: BandFrame) {
        let cable = Ink(0x23202c,.vinyl)
        for side: Float in [-1,1] {
            let amp = side < 0 ? StagePlan.leftAmp : StagePlan.rightAmp
            let plug = amp.point(Vec(-side*0.439,0.216,0.413))
            rod(plug-axisZ*0.126,plug+axisZ*0.073,0.054,.chrome)
            if side < 0 {
                let turn = Vec(-2.79,0.052,-0.49)
                let elbow = Vec(-2.214,0.052,-0.087)
                let corner = Vec(-1.442,0.052,0.149)
                let end = StagePlan.bass.point(StagePlan.cordEnd)
                rod(plug + axisZ*0.056,plug+axisZ*0.119,0.049,.rubber)
                rod(plug + axisZ*0.068,plug+axisZ*0.084,0.054,.brass)
                curve(plug+axisZ*0.12,plug+axisZ*0.37,turn-Vec(0.122,0,0.135),turn,0.036,StagePlan.braid)
                curve(turn,turn+Vec(0.179,0,0.195),elbow-Vec(0.166,0,0.043),elbow,0.036,StagePlan.braid)
                curve(elbow,elbow+Vec(0.342,0,0.088),corner+Vec(0.143,0,-0.221),corner,0.036,StagePlan.braid)
                curve(corner,corner+Vec(-0.142,0,0.297),end+Vec(0.169,0,-0.215),end,0.036,StagePlan.braid)
                continue
            }
            let foot = Vec(side*3.316,0.052,-0.257)
            let lead = StagePlan.guitar.point(Vec(0,0.019,-0.91))
            curve(plug,plug+axisZ*0.41,foot+axisX*side*0.201,foot,0.031,cable)
            curve(foot,foot-axisX*side*0.278,lead+Vec(side*0.204,0,0.092),lead,0.031,cable)
        }
        for ring in 0..<4 {
            let center = Vec(-3.886,0.027+0.022*Float(ring),0.596+0.01*Float(ring))
            put(.hoop,center,Vec(0.609,0.034,0.631+Float(ring)*0.03),cable,turn(Float(ring)*0.49))
        }
        let lead = Ink(0xcca046,.vinyl)
        let input = Vec(2.455,0.081,1.564)
        let ampOut = StagePlan.rightAmp.point(Vec(0.517,0.251,0.413))
        rod(ampOut-axisZ*0.12,ampOut+axisZ*0.068,0.056,.chrome)
        curve(ampOut,Vec(3.614,0.047,-0.683),Vec(3.636,0.043,-0.557),Vec(3.662,0.049,-0.277),0.026,lead)
        curve(Vec(3.662,0.049,-0.277),Vec(4.36,0.046,1.274),Vec(3.214,0.053,1.942),input,0.026,lead,steps: 24)
        for index in 0..<3 {
            let offset = Float(index)
            group(shift(input + Vec(-offset*0.252,0,-offset*0.062)) * turn(-0.187)) {
                box(.zero,Vec(0.198,0.093,0.304),Ink([0x359cac,0xffb22f,0xd76044][index],.aged),0.019)
                box(Vec(0,0.052,-0.053),Vec(0.165,0.048,0.131),.rubber,0.012)
                for side: Float in [-1,1] { can(Vec(side*0.04,0.06,0.102),0.041,0.046,.bone) }
                ball(Vec(0,0.061,0.044),Vec(repeating: 0.023),Ink(0xff6127,.bulb,0.17+frame.moment.guitar*2.7))
                if index > 0 {
                    curve(Vec(0.075,0,0),Vec(0.143,0,-0.18),Vec(0.146,0,-0.192),Vec(0.163,0,0),0.024,cable,steps: 7)
                }
            }
        }
        var leadOut = input + Vec(-0.592,0,-0.141)
        for point in [Vec(1.695,0.051,1.134),Vec(1.913,0.051,0.616)] {
            curve(leadOut,leadOut+Vec(-0.198,0,0.006),point+Vec(0,0,0.145),point,0.026,cable)
            leadOut = point
        }
        let from = Vec(-0.184,0.047,1.231)
        let corner = Vec(-1.683,0.053,0.986)
        curve(from,from+Vec(-0.448,0,-0.503),corner+Vec(0.728,0,1.178),corner,0.025,cable,steps: 24)
        let socket = Vec(-1.54,0.149,-0.127)
        can(socket,0.06,0.103,.chrome,tilt(.pi/2))
        curve(corner,corner+Vec(-0.317,0,-1.028),Vec(-0.569,0.032,0.137),socket+axisZ*0.047,0.025,cable,steps: 21)
    }
}

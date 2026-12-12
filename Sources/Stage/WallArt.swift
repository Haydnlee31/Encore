import Foundation
import simd

extension SetBuilder {
    func rainyPane(_ frame: BandFrame) {
        let trim = Ink(0x392937,.wood)
        let window = Vec(0,2.587,0.093)
        group(shift(window)) {
            box(.zero,Vec(1.768,1.488,0.05),Ink(0x514175,.rain))
            for column: Float in [-1,0,1] {
                let thickness: Float = column == 0 ? 0.056 : 0.101
                box(Vec(0.851*column,0,0.067),Vec(thickness,1.573,0.113),trim,0.014)
                box(Vec(0,0.744*column,0.067),Vec(1.764,thickness,0.113),trim,0.014)
            }
            box(Vec(0,-0.789,0.089),Vec(1.864,0.084,0.293),.walnut,0.018)
            for index in 0...14 {
                let across = Float(index) * 0.115 - 0.799
                let height = 0.681 - 0.074*(0.5 + 0.49*sin(Float(index)*0.43))
                box(Vec(across,height,0.141),Vec(0.116,0.035,0.102),Ink(0x6e4435,.wood),0.011,tilt(0.362))
            }
            let vase = Vec(-0.598,-0.629,0.194)
            can(vase,0.225,0.213,Ink(0xb45f37,.ceramic))
            can(vase+axisY*0.096,0.257,0.049,Ink(0xdf8552,.ceramic))
            for index in 0...6 {
                let direction = Float(index)*2.397
                let branch = Vec(cos(direction)*0.221,0.158 + 0.239*noise(index+2),sin(direction)*0.143)
                let leaf = vase + axisY*0.066 + branch*0.412
                ball(leaf,Vec(0.107,length(branch),0.072),Ink(index%2==0 ? 0x458e60 : 0x5dac78,.paint),orient(branch))
            }
            for index in 0...3 {
                let hue = [0x3f7876,0xd68a50,0xded0a1,0x87344c][index]
                box(Vec(0.501,-0.71+Float(index)*0.055,0.119),Vec(0.346,0.052,0.177),Ink(hue,.printed),0.011,turn(noise(index)*0.252))
            }
        }
        group(shift(Vec(-0.173,1.083,0.168)) * roll(-0.089) * resize(Vec(repeating: 0.894))) { poster(variant: 1) }
        let bottom = Vec(0.863,0.407,0.108)
        rod(bottom,bottom+axisY*1.033,0.041,.steel)
        curve(bottom,bottom-axisY*0.353,Vec(0.353,0.049,0.304),Vec(-0.212,0.045,0.678),0.022,.ink)
    }

    func vinyl(_ width: Float, color: Int) {
        let face = tilt(.pi/2)
        can(.zero,width,0.036,.rubber,face)
        if detail > 0.68 {
            for ring in 0...3 {
                let size = width*(0.56 + Float(ring)*0.114)
                put(.hoop,axisZ*0.018,Vec(size,0.003,size),Ink(0x353349,.vinyl),face)
            }
        }
        can(axisZ*0.021,width*0.409,0.011,Ink(color,.paper),face)
        can(axisZ*0.03,width*0.058,0.013,.brass,face)
    }

    func poster(variant: Int) {
        let paper = Ink(0xf3d3a0,.printed)
        let color = Ink([0xe75a37,0x286a80,0x7e355d,0xd96e48,0x304667,0x512f50][variant],.printed)
        box(.zero,Vec(0.874,1.146,0.022),paper,0.008)
        box(Vec(0,0.065,0.016),Vec(0.772,0.92,0.017),color)
        switch variant {
        case 0:
            can(Vec(-0.034,0.123,0.034),0.611,0.022,Ink(0xfdba5d,.paper),tilt(.pi/2))
            for row in 0...4 {
                box(Vec(0,-0.044-Float(row)*0.052,0.049),Vec(0.748,0.016+Float(row)*0.007,0.011),color)
            }
            put(.star,Vec(-0.178,0.109,0.058),Vec(0.372,0.372,0.031),.ink,roll(0.237))
        case 1:
            group(shift(Vec(0,0.089,0.05))) { vinyl(0.624,color: 0xe5643b) }
            for index in 0...4 {
                box(Vec(0.11 - Float(index)*0.061,-0.159,0.102),Vec(0.022,0.238,0.012),paper,0,roll(-0.472))
            }
        case 3:
            for index in 0...1 {
                group(shift(Vec(0,0.268-0.39*Float(index),0.061)) * roll(index == 0 ? 0.131 : -0.11)) {
                    box(.zero,Vec(0.603,0.348,0.022),.ink,0.009)
                    box(axisY*0.043+axisZ*0.019,Vec(0.518,0.171,0.014),index == 0 ? paper : Ink(0x488e9e))
                    for side: Float in [-1,1] {
                        can(Vec(0.148*side,0.042,0.027),0.122,0.013,.ink,tilt(.pi/2))
                        can(Vec(0.148*side,0.042,0.038),0.061,0.011,paper,tilt(.pi/2))
                    }
                    box(Vec(0,-0.111,0.017),Vec(0.328,0.021,0.012),color)
                }
            }
        case 4:
            for number in 0..<12 {
                let height = 0.089 + noise(number+211)*0.487
                let rail = number%3 == 0 ? Ink(0xe54f4d) : number%2 == 1 ? Ink(0x5ab9ad) : paper
                box(Vec(Float(number)*0.06-0.329,-0.25+0.5*height,0.033),Vec(0.047,height,0.02),rail)
            }
            box(Vec(0,-0.31,0.034),Vec(0.686,0.038,0.022),.brass)
        case 5:
            for index in 0...5 {
                let offset = Float(index)*0.117-0.294
                box(Vec(offset,-0.197,0.037),Vec(0.109,0.324,0.028),paper)
                if index != 2 && index != 5 { box(Vec(offset+0.058,-0.108,0.054),Vec(0.068,0.185,0.011),.ink) }
            }
            put(.star,Vec(0,0.241,0.051),Vec(0.406,0.406,0.022),Ink(0xf28c55),roll(-0.23))
        default:
            let detailInk = Ink(0xf89464,.paper)
            ball(Vec(0.083,0.194,0.021),Vec(0.472,0.466,0.046),detailInk)
            for index in 0...7 {
                let high = 0.119 + noise(index*53+11)*0.436
                box(Vec(Float(index)*0.093-0.326,-0.387+high/2,0.068),Vec(0.084,high,0.011),.ink)
            }
            put(.star,Vec(-0.186,0.271,0.08),Vec(0.257,0.257,0.018),paper,roll(-0.385))
        }
        for side: Float in [-1,1] {
            box(Vec(side*0.33,0.511,0.06),Vec(0.179,0.069,0.012),Ink(0xc69865,.paper),0,roll(-side*0.424))
            box(Vec(side*0.223,-0.475,0.021),Vec(0.288,0.042,0.006),color)
        }
    }

    func recordCorner(_ frame: BandFrame) {
        let wall = Ink(0x312534,.vinyl)
        let switchOn = 0.78 + 2.02*frame.moment.light
        let light = Ink(0xff3528,.bulb,switchOn)
        let led = Ink(0xff9761,.bulb,switchOn*0.937)
        group(shift(Vec(0.328,3.037,0.143))) {
            box(.zero,Vec(1.142,0.413,0.142),.steel,0.052)
            box(axisZ*0.068,Vec(1.018,0.322,0.068),wall,0.034)
            can(Vec(-0.337,0,0.111),0.162,0.032,light,tilt(.pi/2))
            func stroke(_ points: [Vec]) { rope(points,0.026,led) }
            group(shift(Vec(-0.175,0,0.117))) {
                stroke([Vec(0,-0.091,0),Vec(0,0.091,0),Vec(0.119,0.091,0),Vec(0.144,0.068,0),Vec(0.144,0.019,0),Vec(0.113,0,0),.zero])
                stroke([Vec(0.066,0,0),Vec(0.148,-0.093,0)])
                stroke([Vec(0.358,0.091,0),Vec(0.224,0.091,0),Vec(0.224,-0.091,0),Vec(0.358,-0.091,0)])
                stroke([Vec(0.225,0,0),Vec(0.335,0,0)])
                stroke([Vec(0.589,0.069,0),Vec(0.562,0.091,0),Vec(0.465,0.091,0),Vec(0.438,0.061,0),Vec(0.438,-0.065,0),Vec(0.465,-0.091,0),Vec(0.559,-0.091,0),Vec(0.592,-0.067,0)])
            }
            curve(Vec(0.525,-0.106,0),Vec(0.756,-0.246,0.104),Vec(0.42,-1.58,-0.077),Vec(0.524,-2.457,0.171),0.027,.ink)
        }
        group(shift(Vec(-0.497,2.505,0.144)) * roll(0.081)) { poster(variant: 0) }
        group(shift(Vec(0.394,2.143,0.176)) * roll(-0.157) * resize(Vec(repeating: 0.759))) { poster(variant: 2) }
        box(Vec(0,1.647,0.172),Vec(1.723,0.069,0.304),.walnut,0.031)
        for index in 0..<6 {
            let height = 0.205 + noise(index)*0.128
            let color = [0x346074,0x954436,0xfac078,0x252b43,0xfc9452,0x4d4b59][index]
            box(Vec(Float(index)*0.068-0.742,1.676+height/2,0.192),Vec(0.056,height,0.178),Ink(color,.printed),0.011)
        }
        group(shift(Vec(0.121,1.128,0.098))) { vinyl(0.834,color: 0xfaa351) }
    }
}

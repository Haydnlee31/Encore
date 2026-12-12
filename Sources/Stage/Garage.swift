import Foundation
import simd

struct RigPose {
    let lift: Float
    let unfold: Float
    let wings: Float
    let hoist: Float
    let arena: Float
    let city: Float

    init(_ moment: Moment) {
        arena = moment.arena
        city = moment.stars
        let progress = max(arena,city)
        lift = ramp(0,0.75,progress)
        unfold = ramp(0.12,0.84,progress)
        wings = ramp(0.07,0.91,progress)
        hoist = ramp(0.23,0.986,progress)
    }

    func track(_ position: Float) -> Transform {
        let bend: Float = 3.705
        let radius: Float = 0.318
        let angle = min(.pi/2,max(0,(position - bend)/radius))
        let extensionLength = max(0,position - bend - .pi*0.5*radius)
        let distance = min(position,bend) + radius*sin(angle)
        let depth = -3.108 - radius*(1-cos(angle)) - extensionLength
        return shift(Vec(0,distance+1.03*hoist,depth)) * tilt(-angle)
    }

    func flank(_ side: Float) -> Transform {
        shift(Vec(side*3.237,0,-3.143)) * tilt(-unfold*1.581)
    }
}

extension SetBuilder {
    func garage(_ frame: BandFrame, rig: RigPose) {
        let moment = frame.moment
        let leak = moment.build*(1-frame.gentle*0.64)
        let band = Ink(0x2e3646,.aged)
        let support = Ink(0x694436,.wood)
        let seam = Ink(0x69dfee,.bulb,0.103 + 4.6*leak)
        let cables = Ink(0x241d26,.vinyl)
        for index in 0..<21 {
            let height = 0.092 + Float(index)*0.187 + 4.21*rig.lift
            let ridge = Ink([0x354558,0x3c485c,0x344057][index%3],.aged)
            group(rig.track(height)) {
                box(.zero,Vec(4.219,0.182,0.065),ridge,0.018)
                box(Vec(0,0.029,0.038),Vec(4.17,0.081,0.029),Ink(0x394961,.paint),0.014)
                if index == 1 {
                    box(Vec(0,0,0.051),Vec(0.486,0.118,0.069),.rubber,0.022)
                    rod(Vec(-0.173,0,0.128),Vec(0.173,0,0.128),0.045,.steel)
                }
            }
        }
        if rig.lift < 0.99 {
            for gap in 0..<5 {
                let fraction = Float(gap) * 0.736 + rig.lift*4.21
                if fraction < 3.691 {
                    box(Vec(0,fraction+0.19,-3.17),Vec(4.21,0.044,0.022),seam)
                }
            }
        }
        for side: Float in [-1,1] {
            group(rig.flank(side)) {
                box(Vec(0,2.038,-0.026),Vec(2.214,4.132,0.147),Ink(side < 0 ? 0x5c484b : 0x824938,.masonry),0.04)
                box(Vec(0,0.092,0.069),Vec(2.21,0.18,0.12),.walnut,0.024)
                for edge: Float in [-1,1] {
                    box(Vec(edge*1.022,2.028,0.086),Vec(0.142,4.058,0.133),support,0.018)
                }
                box(Vec(0,3.818,0.102),Vec(2.198,0.123,0.184),support,0.021)
                if side < 0 { rainyPane(frame) } else { recordCorner(frame) }
            }
            let post = Vec(side*2.127,2.025 - 4.31*ramp(0.53,1,rig.hoist),-3.044)
            box(post,Vec(0.128,4.051,0.249),band,0.028)
            box(post+Vec(-side*0.069,0,0.119),Vec(0.02,4.031,0.027),seam,0.008)
            for height: Float in [0.284,1.432,2.713,3.696] {
                box(Vec(post.x,post.y-2.025+height,-2.91),Vec(0.156,0.113,0.04),.steel,0.011)
                can(Vec(post.x,post.y-2.025+height,-2.884),0.037,0.027,.chrome,tilt(.pi/2))
            }
            let hinge = shift(Vec(side*4.343,0,-3.142)) * turn(side*rig.wings*1.57) * roll(-side*1.681*rig.hoist)
            group(hinge) {
                box(Vec(0,2.025,2.098),Vec(0.152,4.101,4.267),Ink(0x543630,.wood),0.036)
                for number in 0...8 {
                    let height = Float(number)*0.424 + 0.227
                    box(Vec(-side*0.11,height,2.135),Vec(4.169,0.416,0.069),Ink(number%2 == 0 ? 0x624036 : 0x6d4234,.wood),0.019,turn(.pi/2))
                }
                for number in 0...3 {
                    let depth = Float(number)*1.344 + 0.162
                    box(Vec(-side*0.144,1.983,depth),Vec(0.177,4.039,0.137),support,0.023)
                    box(Vec(-side*0.234,1.992,depth),Vec(0.021,3.723,0.032),Ink(0xff9f51,.bulb,0.042 + 2.76*leak+1.11*rig.arena),0.009)
                }
                let angle = turn(-side * .pi/2)
                group(shift(Vec(-side*0.183,2.246,0.894)) * angle) { poster(variant: side < 0 ? 1 : 3) }
                if detail > 0.72 {
                    group(shift(Vec(-side*0.183,2.617,2.175)) * angle * roll(-side*0.076)) { poster(variant: side < 0 ? 4 : 5) }
                    group(shift(Vec(-side*0.183,1.437,2.166)) * angle) { vinyl(0.849,color: side < 0 ? 0xdc5435 : 0x67c7c0) }
                }
            }
            let rail = shift(Vec(4.244*side,4.039+rig.hoist*0.68,-3.12)) * turn(side*rig.wings*1.57)
            group(rail) {
                box(Vec(0,0,2.119),Vec(0.282,0.239,4.371),support,0.032)
                for number in 0...9 {
                    let depth = Float(number)*0.428
                    let height = -0.326 + 0.249*pow((depth-2)/2,2)
                    let anchor = Vec(-side*0.245,height,depth)
                    rod(anchor,anchor-axisY*0.089,0.027,cables)
                    ball(anchor-axisY*0.13,Vec(0.076,0.091,0.076),Ink(0xffb164,.bulb,2.36))
                }
                curve(Vec(-side*0.245,-0.075,0),Vec(-side*0.245,-0.426,1.31),Vec(-side*0.245,-0.426,2.61),Vec(-side*0.245,-0.075,4),0.018,cables)
            }
        }
        group(shift(Vec(0,4.113+1.19*rig.hoist,-3.13)) * tilt(-rig.hoist*1.452)) {
            box(Vec(0,0,0.701),Vec(8.792,0.127,1.802),.walnut,0.036)
            for corner: Float in [-1,1] {
                box(Vec(0,-0.089,0.773+corner*0.755),Vec(8.769,0.153,0.178),support,0.014)
            }
            for index in -4...4 { box(Vec(Float(index),-0.11,0.704),Vec(0.113,0.114,1.853),support,0.018) }
        }
        let rigHeight = 3.868 + 0.869*rig.hoist
        group(shift(Vec(0,rigHeight,-2.457))) {
            box(.zero,Vec(8.39,0.133,0.133),band,0.055)
            for side: Float in [-1,1] {
                rod(Vec(1.083*side,0,0),Vec(1.083*side,-0.557,0),0.03,.steel)
                let cord = Vec(side*3.997,-0.058,0)
                curve(cord,cord+Vec(-side*1.033,-0.665,0.067),Vec(2.082*side,-0.51,0.03),Vec(side*1.37,0,0),0.016,cables,steps: 20)
                for number in 0...6 {
                    let phase = Float(number)/6
                    let depth: Float = 0.05
                    let anchor = Vec(side*(3.979-2.588*phase),-0.065-0.431*sin(.pi*phase),depth)
                    can(anchor-axisY*0.027,0.054,0.079,.rubber)
                    let power = 2.8 + 0.59*sin(Float(number)*1.42+frame.clock*0.63)
                    ball(anchor-axisY*0.101,Vec(0.085,0.109,0.085),Ink(number == 3 ? 0xff6c42 : 0xffc074,.bulb,power))
                }
            }
            let dip = 0.013*sin(frame.clock * 1.31)*frame.motion
            group(shift(Vec(0,-0.612+dip,0.065)) * roll(0.035)) { neon(frame) }
        }
        for side: Float in [-1,1] {
            let base = Vec(3.574*side,3.974 + rig.hoist*0.807,-0.606 - 0.352*rig.hoist)
            let sway = 0.038 * sin(frame.clock * 1.871 + side)*frame.motion
            let angle = 0.417*side*rig.hoist + sway
            let cast = Ink(0x3c3744,.aged)
            rod(base,Vec(side*4.082,rigHeight,-2.457),0.082,.steel)
            group(shift(base) * roll(angle)) {
                let shade = Vec(0,-0.622,0)
                rod(.zero,shade,0.021,.ink)
                can(shade+axisY*0.202,0.144,0.166,cast)
                put(.dome,shade,Vec(0.613,0.362,0.613),cast)
                put(.hoop,shade,Vec(0.634,0.038,0.634),.brass)
                let glow = 3.27 - 1.03*frame.gentle + 0.27*moment.light
                can(shade-axisY*0.018,0.556,0.021,Ink(0xffaa55,.bulb,glow))
                ball(shade-axisY*0.042,Vec(0.127,0.167,0.127),Ink(0xffe09a,.bulb,glow))
                beam(shade-axisY*0.038,Vec(0,-3.87,0),start: 0.267,end: 1.486,ink: Ink(0xffad50,.bulb,0.082*(1-rig.hoist)))
            }
        }
    }

    private func neon(_ frame: BandFrame) {
        let moment = frame.moment
        let power = (1-frame.gentle*0.54) * (2.78 + moment.light + moment.build*0.67 - 1.46*moment.stars)
        for row: Float in [-1,1] { rod(Vec(-1.67,row*0.217,-0.058),Vec(1.67,row*0.217,-0.058),0.033,.steel) }
        sculpt(.marquee,Vec(0,0,-0.017),Ink(0xff5730,.bulb,0.69*power),scale: Vec(1.007,1.029,1.02))
        sculpt(.marquee,Vec(0,0,0.018),Ink(0xffad58,.bulb,power))
        for side: Float in [-1,1] {
            put(.star,Vec(side*1.844,0.012,0.024),Vec(0.313,0.313,0.049),Ink(0xff6443,.bulb,power*0.74),roll(-side*0.29))
        }
        curve(Vec(-1.157,-0.357,0),Vec(-0.67,-0.315,0),Vec(0.62,-0.318,0),Vec(1.223,-0.36,0),0.023,Ink(0xff6742,.bulb,power*0.85),steps: 26)
    }
}

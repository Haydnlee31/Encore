import Foundation
import simd

extension SetBuilder {
    private func pedalTransform(_ frame: BandFrame, bass: Bool) -> Transform {
        let pressure = bass ? frame.pedalPressure : 1 - frame.hatSeparation
        return shift(Vec(bass ? 0 : -0.356,0.038,-0.113)) * tilt(pressure * 0.325 - 0.385)
    }

    func drumSet(_ frame: BandFrame) {
        let cherry = Ink(0xb44635,.wood)
        let batter = Ink(0xf2d7b3,.paper)
        let kick = frame.pedal.impulse(frame.time,17)
        let upright = tilt(.pi/2)
        can(Vec(0,0.4,0.547),0.76,0.48,cherry,upright)
        for side: Float in [-1,1] {
            let front = 0.547 + 0.24 * side
            can(Vec(0,0.4,front),0.765,0.035,.chrome,upright)
            can(Vec(0,0.4,front + side * 0.018),0.697,0.027,side > 0 ? .rubber : batter,upright)
            put(.hoop,Vec(0,0.4,front + side * 0.034),Vec(0.67,0.015,0.67),.brass,upright)
            rod(Vec(side*0.28,0.30,0.63),Vec(side*0.44,0.025,0.73),0.035,.chrome)
            ball(Vec(side*0.44,0.035,0.73),Vec(0.105,0.068,0.105),.rubber)
        }
        for index in 0..<10 {
            let angle = Float(index) * tau / 10
            let rim = Vec(cos(angle) * 0.366,0.4 + sin(angle) * 0.366,0.547)
            rod(rim - axisZ*0.248,rim + axisZ*0.248,0.023,.chrome)
            ball(rim + axisZ*0.26,Vec(repeating: 0.035),.chrome)
        }
        put(.star,Vec(0,0.42,0.824 + kick * 0.009),Vec(0.385,0.385,0.01),Ink(0xffc85b,.paint,0.16+kick*0.46),roll(-0.18))
        let axle = Vec(0,0.108,0.228)
        let angle = (frame.pedalPressure - 1) * 0.55
        let felt = axle + tilt(angle).point(axisY * 0.292)
        for bass in [true,false] {
            let tread = pedalTransform(frame,bass: bass)
            group(tread) {
                box(Vec(0,0,0.152),Vec(0.154,0.03,0.304),.steel,0.013)
                for line in -2...2 { box(Vec(Float(line)*0.024,0.016,0.152),Vec(0.01,0.006,0.22),.rubber) }
            }
            rod(tread.point(Vec(0,0,0.302)),bass ? axle : Vec(-0.39,0.038,0.21),0.026,.chrome)
        }
        for side: Float in [-1,1] {
            let end = axle + axisX * (side*0.084)
            rod(end - axisY * 0.096,end,0.024,.steel)
            rod(end,axle,0.032,.chrome)
        }
        let hat = Kit.surface(.hat)
        curve(Vec(-0.39,0.038,0.21),Vec(-0.18,0.018,-0.495),Vec(0.73,0.019,-0.408),Vec(hat.x,0.055,hat.z),0.014,.rubber,steps: 18)
        rod(axle,felt,0.023,.chrome)
        ball(felt,Vec(0.095,0.105,0.095),.bone)
        if frame.overlay {
            let nearest = [frame.pedal.previous,frame.pedal.next].compactMap { $0 }.min {
                abs($0.contact - frame.time) < abs($1.contact - frame.time)
            }
            let ink = nearest?.forecast == true ? 0xffc326 : 0x47ffb8
            ball(felt,Vec(repeating: 0.112),Ink(abs(felt.z - 0.228) < 0.006 ? ink : 0xf16844,.bulb,1.9))
        }

        func stand(_ top: Vec, _ foot: Vec) {
            rod(top,foot,0.031,.chrome)
            can(blend(top,foot,0.38),0.058,0.12,.steel)
            for index in 0...2 {
                let angle = tau * Float(index) / 3
                let toe = foot + Vec(cos(angle) * 0.165,-0.025,sin(angle) * 0.165)
                rod(foot + axisY * 0.17,toe,0.024,.chrome)
                ball(toe,Vec(0.058,0.035,0.058),.rubber)
            }
        }
        for kind in [DrumVoice.snare,.tomLow,.tomHigh] {
            let top = Kit.surface(kind)
            let width: Float = kind == .snare ? 0.49 : kind == .tomLow ? 0.52 : 0.40
            let height: Float = kind == .snare ? 0.18 : kind == .tomLow ? 0.34 : 0.225
            if kind != .tomHigh { stand(top - axisY * height,Vec(top.x,0.055,top.z)) }
            can(top - axisY * (height * 0.5 + 0.005),width,height - 0.01,kind == .snare ? .steel : cherry)
            can(top - axisY * 0.023,width + 0.016,0.043,.chrome)
            can(top - axisY * 0.009,width - 0.039,0.018,batter)
            put(.hoop,top,Vec(width + 0.016,0.022,width + 0.016),.chrome)
            can(top - axisZ * (width * 0.366) + axisY * 0.0009,0.034,0.0016,.walnut)
            can(top - axisY * height,width + 0.01,0.026,.chrome)
            for index in 0..<8 {
                let angle = Float(index) * tau / 8
                let rim = top + Vec(cos(angle),0,sin(angle)) * width * 0.495
                rod(rim - axisY * height,rim - axisY * 0.012,0.022,.chrome)
                ball(rim - axisY * height * 0.33,Vec(0.041,0.054,0.041),.chrome)
            }
        }
        for kind in [DrumVoice.hat,.crash] {
            let isHat = kind == .hat
            let event = isHat ? frame.hat : frame.crash
            let center = Kit.surface(kind)
            let width = Kit.cymbalWidth(kind)
            stand(center,Vec(center.x,0.055,center.z))
            let following = isHat ? frame.nextHat : frame.nextCrash
            let age = Float(max(0,frame.time - (event?.contact ?? -9) - Double(frame.dwell)))
            let damping = ramp(frame.dwell,0.068,Float((following?.contact ?? frame.time + 1)-frame.time))
            let strike = ((event?.aim ?? center) - center) / width
            let energy = (event?.strength ?? 0) * exp(-(isHat ? 11 : 4.5) * age) * damping
            let vibration = energy * sin(age * (isHat ? 52 : 38)) * (isHat ? 0.56 : 1.12)
            let angle = roll(-strike.x * vibration) * tilt(strike.z * vibration + energy * 0.025 * sin(52 * age))
            let bronze = Ink(isHat ? 0xf9b448 : 0xffca60,.metal)
            if isHat {
                let opening = frame.hatSeparation * 0.081
                put(.cymbal,center - axisY * (0.068 + opening),Vec(width,0.066,width),.brass,tilt(.pi))
            }
            group(shift(center) * angle) {
                put(.cymbal,.zero,Vec(width,0.106,width),bronze)
                put(.hoop,Vec(0,-0.018,0),Vec(width * 0.83,0.006,width*0.83),.brass)
                can(Vec(0,0.052,0),0.054,0.045,.rubber)
                can(Vec(0,0.092,0),0.022,0.058,.chrome)
            }
        }
    }

    func arm(from shoulder: Vec, to wrist: Vec, bend: Vec, width: Float, sleeve: Ink, paw: Ink) {
        let reach = wrist - shoulder
        guard length(reach) > 0.0001 else { return }
        let direction = normalize(reach)
        let projected = bend - dot(bend,direction) * direction
        let pole = length(projected) > 0.0001 ? normalize(projected) : axisY
        let amount = sqrt(max(0.001,0.22 * 0.22 - length_squared(reach) * 0.25))
        let elbow = blend(shoulder,wrist,0.54) + pole * amount
        let cuff = blend(elbow,wrist,0.60)
        func segment(_ first: Vec, _ second: Vec, _ diameter: Float, _ ink: Ink) {
            ball((first + second) * 0.5,Vec(diameter,distance(first,second) + diameter * 0.86,diameter),ink,orient(second-first))
        }
        segment(shoulder,elbow,width,sleeve)
        segment(elbow,cuff,width * 0.91,sleeve)
        rod(blend(elbow,wrist,0.46),blend(elbow,wrist,0.72),width * 0.96,sleeve)
        segment(cuff,wrist,width * 0.70,paw)
        sculpt(.mitten,wrist,paw,orient(wrist-cuff),scale: Vec(repeating: width * 5.07))
    }

    func drummer(_ frame: BandFrame, withKit: Bool = true) {
        let moment = frame.moment
        let time = frame.clock
        let sway = sin(time * 1.93) * 0.025 * frame.motion
        let salute = moment.repeatCount >= 2 ? moment.signature : 0
        let bounce = (moment.kick + moment.snare * 0.74 + salute * 0.79) * frame.motion
        let fur = Ink(0xb96a39,.plush)
        let muzzle = Ink(0xf7bd7c,.plush)
        let shirt = Ink(0xf4a52b,.velvet)
        let jacket = Ink(0x294454,.velvet)
        let shoulder = Vec(sway,1.061 - bounce * 0.054,-0.265)
        can(Vec(0,0.57,-0.35),0.56,0.095,.rubber)
        can(Vec(0,0.30,-0.35),0.067,0.52,.chrome)
        for side: Float in [-1,1] {
            let tread = pedalTransform(frame,bass: side > 0)
            let foot = tread.point(Vec(0,0.109,0.15))
            let hip = Vec(side * 0.19,0.66,-0.29)
            let knee = Vec(side * 0.28,0.451 + foot.y * 0.34,0.018)
            rod(hip,knee,0.217,jacket)
            rod(knee,foot,0.19,jacket)
            ball(knee,Vec(repeating: 0.218),jacket)
            group(tread) {
                ball(Vec(0,0.109,0.149),Vec(0.22,0.167,0.301),.rubber)
                ball(Vec(0,0.061,0.151),Vec(0.224,0.085,0.306),.bone)
            }
        }
        sculpt(.jersey,shoulder - axisY * 0.14,shirt,roll(-sway),scale: Vec(1.11,1.09,1.06))
        for side: Float in [-1,1] {
            box(shoulder + Vec(side*0.181,-0.037,0.235),Vec(0.077,0.386,0.065),jacket,0.024,roll(side * -0.132))
            can(shoulder + Vec(side*0.161,-0.149,0.284),0.052,0.021,.brass,tilt(.pi/2))
        }
        group(shift(shoulder + Vec(0,0.51 - bounce * 0.026,0.003)) * turn(-moment.look * 0.42 + sway*3) * tilt(0.085 + bounce * 0.141) * roll(sway * 2)) {
            sculpt(.bearHead,.zero,fur)
            for side: Float in [-1,1] {
                ball(Vec(side*0.398,0.325,-0.068),Vec(0.369,0.376,0.21),fur)
                ball(Vec(side*0.407,0.331,0.019),Vec(0.221,0.219,0.085),Ink(0x653633,.plush))
                ball(Vec(side*0.532,0.02,-0.012),Vec(0.171,0.411,0.344),.rubber)
                ball(Vec(side*0.587,0.018,0.01),Vec(0.142,0.31,0.271),shirt)
                let opening = blink(time,phase: 0.6)
                ball(Vec(side * 0.205,0.035,0.39),Vec(0.082,0.024 + opening * 0.088,0.063),.lens)
                if opening > 0.51 { ball(Vec(side * 0.202 - 0.012,0.053,0.422),Vec(repeating: 0.021),.bone) }
                ball(Vec(side * 0.205,0.143,0.382),Vec(0.116,0.031,0.042),.ink,turn(side * 0.22) * roll(side*(0.17+0.16*bounce)))
                ball(Vec(side*0.319,-0.077,0.369),Vec(0.127,0.055,0.04),Ink(0xf28b67,.plush),turn(side*0.54))
            }
            ball(Vec(0,-0.104,0.415),Vec(0.377,0.264,0.157),muzzle)
            ball(Vec(0,-0.052,0.493),Vec(0.139,0.093,0.073),.lens)
            curve(Vec(-0.076,-0.141,0.486),Vec(-0.061,-0.178,0.49),Vec(0.033,-0.174,0.492),Vec(0.075,-0.135,0.483),0.016,.ink,steps: 7)
            sculpt(.woolCap,Vec(0,0.198,0),shirt)
            sculpt(.woolBand,Vec(0,0.212,0),Ink(0xed9826,.velvet))
            ball(Vec(-0.055,0.591,-0.045),Vec(0.176,0.177,0.179),shirt)
            group(shift(Vec(0.14,0.275,0.446)) * turn(0.224) * roll(0.08)) {
                box(.zero,Vec(0.133,0.102,0.026),.bone,0.012)
                put(.star,Vec(0,0,0.016),Vec(0.078,0.078,0.008),Ink(0x713f32,.leather))
            }
        }
        for hand in [Limb.left,.right] {
            let pose = frame.stick(hand)
            let vector = normalize(pose.tip - pose.grip)
            let armStart = shoulder + axisX * (0.305 * hand.side)
            arm(from: armStart,to: pose.grip,bend: Vec(hand.side,-1,0),width: 0.191,sleeve: shirt,paw: fur)
            rod(pose.grip - vector * 0.151,pose.tip - vector * 0.042,0.032,Ink(0xffda90,.wood))
            rod(pose.tip - vector * 0.058,pose.tip,0.019,.bone)
            ball(pose.tip,Vec(repeating: 0.033),.bone)
            ball(pose.grip + Vec(-hand.side * 0.035,0.033,0.066),Vec(0.115,0.077,0.071),muzzle)
            if frame.overlay {
                let mark = pose.contact.map { $0.forecast ? 0xffc326 : 0x47ffb8 } ?? 0xf16844
                ball(pose.tip,Vec(repeating: 0.068),Ink(mark,.bulb,1.37))
                if let strike = pose.contact {
                    let pin = strike.aim + axisY * 0.007
                    put(.hoop,pin,Vec(0.142,0.008,0.142),.ink)
                    put(.hoop,pin + axisY * 0.004,Vec(0.122,0.011,0.122),Ink(mark,.bulb,1.58))
                }
            }
        }
        if withKit { drumSet(frame) }
    }
}

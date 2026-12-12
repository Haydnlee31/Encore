import Foundation
import simd

extension SetBuilder {
    func vocalist(_ frame: BandFrame) {
        let time = frame.clock
        let moment = frame.moment
        let motion = frame.motion
        let fur = Ink(0xfde8d5,.plush)
        let pink = Ink(0xda416d,.velvet)
        let shawl = Ink(0xf48292,.velvet)
        let plum = Ink(0x713055,.leather)
        let rush = moment.handsFree
        let sip = frame.habit(0.86,every: 12.51,hold: 0.317,seed: 100)
        let share = frame.habit(1.19,every: 10.72,hold: 0.717,seed: 51)
        let place = ramp(0,0.68,rush)
        let resting = 1-place
        let playing = ramp(0.47,0.99,rush)
        let phrasing = moment.voice * (0.73+0.27*sin(time*8.61))
        let cue = moment.cue * motion
        let sway = (sin(time*1.973)*0.023 + (0.071*moment.keys + 0.03*moment.ready)*sin(moment.phrase*0.25) - 0.078*phrasing) * motion
        let salute = moment.repeatCount >= 2 ? moment.signature : 0
        let sinking = (0.032 * (moment.fingers + moment.beat) + 0.061*salute) * motion
        let shoulder = Vec(sway,1.013 + frame.inhale - sinking,phrasing*0.089 - resting*0.039)
        let body = shift(shoulder) * roll(-sway * 0.74) * turn(-0.089*phrasing)
        boots(Vec(sway*0.4,0.627-sinking*0.5,-0.04),stance: 0.173,trouser: plum,shoe: pink)
        group(body) {
            sculpt(.jersey,Vec(0,-0.121,0),pink,scale: Vec(1.04,1.09,1.04))
            ball(Vec(0,-0.183,-0.317),Vec(repeating: 0.252),fur)
            for side: Float in [-1,1] {
                ball(Vec(0.114*side,0.057,0.211),Vec(0.251,0.203,0.113),.bone,turn(side*0.24)*roll(side*0.39))
            }
            can(Vec(0,0.125,0),0.627,0.128,shawl)
            sculpt(.sash,Vec(-0.269,0.115,0.127),shawl,roll(-0.74-0.185*sin(time*3.15)*motion) * tilt(0.183))
            for index in 0..<3 {
                can(Vec(0,-0.056-0.089*Float(index),0.299),0.044,0.023,.brass,tilt(.pi/2))
            }
        }
        let focus = -cue*0.397 - share*0.772 + moment.look*0.47 - moment.voice*0.224
        let nod = 0.076 + 0.124*resting + sinking*1.74 - 0.319*moment.build - 0.193*cue + sip*0.072
        let head = shift(shoulder+Vec(sway*0.32,0.485-sinking*0.463,0.013)) * turn(focus * motion) * tilt(nod*motion) * roll(-sway*1.04 + cue*0.114)
        group(head) {
            sculpt(.rabbitHead,.zero,fur)
            let open = blink(time,phase: 2.62) * (1 - sip*0.966)
            let wobble = 0.042*sin(time*2.17-0.56) + 0.144*moment.fingers + moment.beat*0.061
            for side: Float in [-1,1] {
                let bend = side > 0 ? -0.152 - 0.208*cue : 0.254 + 0.183*resting
                let ear = roll(bend + (sway + wobble*side)*motion) * tilt(-0.352 + 0.197*side + 0.146*motion*sin(time*2.093 + side))
                sculpt(.rabbitEar,Vec(side*0.189,0.336,-0.09),fur,ear,scale: Vec(1,side > 0 ? 1 : 0.923,1),accent: 0xf9a8a9)
                eye(Vec(side*0.202,0.032,0.386),side: side,open: open,size: 1.121)
                if open > 0.42 {
                    rod(Vec(side*0.218,0.057,0.405),Vec(side*0.263,0.084,0.391),0.017,.ink)
                }
                let brow = 0.143 + (side < 0 ? max(cue,moment.look)*0.061 : 0.014)
                ball(Vec(side*0.199,brow,0.365),Vec(0.104,0.022,0.032),Ink(0x80423c),turn(side*0.31) * roll(-side*0.178))
                ball(Vec(side*0.323,-0.076,0.369),Vec(0.146,0.067,0.047),Ink(0xf59094,.plush),turn(side*0.595))
            }
            ball(Vec(0,-0.042,0.443),Vec(0.087,0.062,0.049),Ink(0xaa5c58,.vinyl))
            let small = Vec(0,-0.091,0.445)
            for side: Float in [-1,1] {
                curve(small,small+Vec(side*0.02,-0.039,0),Vec(side*0.06,-0.121,0.441),Vec(side*0.084,-0.093,0.433),0.014,.ink,steps: 6)
            }
            if phrasing > 0.08 {
                ball(Vec(0,-0.103 - 0.04*phrasing,0.437),Vec(0.102,0.108*phrasing,0.034),Ink(0x722742,.velvet))
            }
            group(shift(Vec(0.042,0.328,0.007)) * roll(-0.209)) {
                sculpt(.beret,.zero,pink,scale: Vec(0.914,0.90,0.933))
                can(Vec(0.08,0.232,-0.038),0.059,0.102,plum,roll(0.36))
                put(.star,Vec(0.303,0.078,0.372),Vec(0.126,0.126,0.042),.brass,turn(0.41) * roll(0.191))
            }
        }

        let cupped = shoulder + Vec(0,-0.117 + sip*0.119,0.429 + sip*0.056)
        let cup = blend(cupped,Vec(0.637,0.871,0.474),place) + axisY * (sin(place * .pi) * 0.076)
        mug(cup,frame)
        keyboard(frame)
        for side: Float in [-1,1] {
            let grip = cup + Vec(side*0.129,0.087,0.006)
            let toward = side < 0 ? ramp(0,0.35,rush) : ramp(0.67,1,rush)
            let down = keyPressure(moment,side: side)
            let key = keyPosition(moment,side: side)
            let rest = Vec(side*0.263,1.008,0.364)
            let active = Vec(key,0.972 - 0.049*down,0.488)
            let play = blend(rest,active,min(1,moment.keys*3.48))
            let raised = Vec(-0.643,1.404 + moment.beat*0.069,0.304)
            let gesture = blend(play,raised,side < 0 ? cue : 0)
            var wrist = blend(grip,gesture,toward)
            wrist.y += sin(toward * .pi) * 0.106
            arm(from: body.point(Vec(side*0.271,0,0)),to: wrist,bend: Vec(side,-0.71,0.11),width: 0.18,sleeve: pink,paw: fur)
            ball(wrist + Vec(-side*0.057,0.034,0.042),Vec(0.094,0.086,0.081),fur)
            if playing > 0.27 {
                for finger in -1...1 {
                    let tip = wrist + Vec(Float(finger)*0.042,-0.041,0.045)
                    ball(tip,Vec(0.049,0.082,0.084),fur)
                }
            }
        }
        microphone()
    }

    private func keyPosition(_ moment: Moment, side: Float) -> Float {
        let phrase = moment.phrase * (side > 0 ? 0.21 : 0.13)
        return side * (0.23 + 0.114*sin(phrase) + (moment.pitch-0.5)*0.112)
    }

    private func keyPressure(_ moment: Moment, side: Float) -> Float {
        moment.fingers * (moment.keyboardSide == side ? 1 : 0.32)
    }

    private func keyboard(_ frame: BandFrame) {
        let moment = frame.moment
        let casework = Ink(0xa12b43,.paint)
        for side: Float in [-1,1] {
            let base = Vec(side*0.497,0.05,0.474+side*0.021)
            rod(base,Vec(-side*0.497,0.709,base.z),0.049,.steel)
            rod(base-axisZ*0.204,base+axisZ*0.204,0.062,.rubber)
            rod(Vec(side*0.567,0.672,0.321),Vec(side*0.567,0.672,0.604),0.045,.rubber)
        }
        can(Vec(0,0.38,0.49),0.104,0.105,.chrome,tilt(.pi/2))
        box(Vec(0,0.752,0.517),Vec(1.476,0.148,0.42),casework,0.038)
        box(Vec(0,0.804,0.675),Vec(1.463,0.119,0.146),casework,0.034)
        box(Vec(-0.019,0.747,0.727),Vec(1.366,0.017,0.012),.brass)
        for side: Float in [-1,1] {
            box(Vec(side*0.651,0.778,0.507),Vec(0.186,0.182,0.439),.walnut,0.024)
        }
        for index in 0..<21 {
            let center = Float(index-10)*0.053
            let side: Float = index < 10 ? -1 : 1
            let near = abs(center - keyPosition(moment,side: side))
            let held = near < 0.074 ? keyPressure(moment,side: side) : 0
            box(Vec(center,0.844 - held*0.014,0.467),Vec(0.051,0.054,0.308),.bone,0.008,tilt(-held*0.083))
            if ![2,6].contains(index%7) {
                box(Vec(center+0.027,0.886 - held*0.014,0.535),Vec(0.031,0.047,0.174),.ink,0.009,tilt(-held*0.083))
            }
        }
        for index in 0..<3 {
            can(Vec(-0.654,0.889,0.392+Float(index)*0.113),0.063,0.055,.rubber)
        }
        for index in -2...2 {
            let offset = abs(Float(index))
            let level = moment.keys * (1 - offset * 0.33)
            box(Vec(Float(index)*0.04,0.802,0.753),Vec(0.018,0.078-0.02*offset,0.013),Ink(0xffda96,.glow,0.17+level*1.28),0.004)
        }
        box(Vec(0.353,0.034,0.209),Vec(0.123,0.064,0.253),.steel,0.02,tilt(-0.103))
        curve(Vec(0.353,0.03,0.108),Vec(0.331,0.018,-0.431),Vec(0.844,0.020,-0.214),Vec(0.671,0.016,0.501),0.021,.ink)
        curve(Vec(0.671,0.016,0.501),Vec(1.034,0.249,0.507),Vec(1.035,0.71,0.45),Vec(0.735,0.748,0.402),0.021,.ink)
    }

    private func microphone() {
        let bottom = Vec(-0.819,0.033,0.41)
        let top = Vec(-0.819,1.18,0.41)
        let ring = Vec(-0.317,1.261,0.618)
        let end = Vec(-0.15,1.35,0.601)
        can(bottom,0.351,0.062,.rubber)
        rod(bottom,top,0.034,.steel)
        rod(top+Vec(-0.088,-0.02,-0.043),ring,0.025,.chrome)
        ball(top,Vec(repeating: 0.093),.ink)
        let vector = normalize(end-ring)
        rod(ring-vector*0.094,end,0.069,.ink)
        rod(end-vector*0.077,end-vector*0.055,0.096,.brass)
        ball(end,Vec(0.134,0.167,0.134),Ink(0x726c75,.speaker),orient(vector))
        curve(ring-vector*0.094,Vec(-0.57,1.116,0.605),Vec(-0.98,1.16,0.395),top-axisY*0.268,0.015,.rubber)
        curve(top-axisY*0.268,Vec(-0.769,0.714,0.434),Vec(-1.056,0.113,0.52),bottom,0.015,.rubber)
    }

    private func mug(_ center: Vec, _ frame: BandFrame) {
        let butter = Ink(0xffbd50,.ceramic)
        group(shift(center)) {
            sculpt(.cup,.zero,butter)
            put(.ring,Vec(0.077,0.097,0),Vec(0.138,0.029,0.152),butter,tilt(.pi/2))
            can(Vec(0,0.173,0),0.153,0.012,Ink(0x754028,.glass))
            put(.star,Vec(0,0.105,0.096),Vec(0.113,0.113,0.01),.bone,roll(0.196))
            for index in 0..<3 {
                let age = (0.56*frame.clock + Float(index)*0.333).truncatingRemainder(dividingBy: 1)
                let size = 0.022 * sin(.pi*age) * (1 - frame.moment.ready)
                if size > 0.002 {
                    ball(Vec(0.043*sin(frame.clock*2.31 + 6.4*age),0.208+age*0.169,0.037),Vec(size,size*1.45,size),.bone)
                }
            }
        }
    }
}

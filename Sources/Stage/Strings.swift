import Foundation
import simd

extension SetBuilder {
    func stringPlayer(_ frame: BandFrame, bass: Bool) {
        let moment = frame.moment
        let time = frame.clock
        let direction: Float = bass ? -1 : 1
        let jacket = Ink(bass ? 0x26acaa : 0x432b3a,.leather)
        let trim = Ink(bass ? 0x97e4db : 0xef4635,.velvet)
        let fur = Ink(bass ? 0x36486a : 0xf47b33,.plush)
        let cream = Ink(0xffeac9,.plush)
        let paw = bass ? cream : Ink(0x63353a,.plush)
        let denim = Ink(bass ? 0x333049 : 0x353658,.velvet)
        let rest = 1 - ease(moment.handsFree)
        let action = bass ? moment.bass : moment.guitar
        let lick = bass ? moment.pluck : moment.pick
        let lift: Float = bass || frame.motion < 0.5 ? 0 : ease(moment.step)
        let beat = moment.phrase * (bass ? 0.25 : 0.5)
        let answers = bass == (moment.motif > 0.5) || moment.repeatCount >= 2
        let salute: Float = answers ? moment.signature * (moment.repeatCount > 0 ? 1 : 0.62) : 0
        let swing = sin(beat + direction * 0.72) * (0.033*moment.ready + 0.095*action)
        let idle = sin(time * (bass ? 1.72 : 2.12)) * (0.023 + rest*0.017)
        let look = bass ? moment.look + frame.habit(1.5,every: 9.67,hold: 0.73,seed: 91) : -0.64 * moment.cue - frame.habit(2.6,every: 13.21,hold: 0.6,seed: 130)
        let sway = (idle + swing + look * 0.091) * frame.motion
        let bob = (0.034*moment.beat + (bass ? 0.068 : 0.048)*lick + 0.074*salute) * frame.motion
        let waist = Vec(sway*0.38,0.64 - bob*0.55,-0.03 - lift*0.055)
        let shoulder = waist + Vec(sway*0.71,0.404 - bob*0.45 + frame.inhale,0.01 + lift * 0.065)
        let body = shift(shoulder) * roll(-sway*0.74) * turn(sway*0.34)
        boots(waist,stance: bass ? 0.229 : 0.278,step: bass ? nil : (frame.motion < 0.5 ? 0 : moment.step),
              trouser: denim,shoe: bass ? jacket : trim)
        if bass {
            sculpt(.catTail,waist + Vec(0.136,-0.033,-0.212),fur,turn(-0.23) * roll(-0.796 + sin(time*1.37)*frame.motion*0.147) * tilt(-0.293),accent: 0x8fdfdb)
        } else {
            sculpt(.foxTail,waist + Vec(-0.116,-0.075,-0.179),fur,turn(0.103) * roll(1.04 + frame.motion*0.182*sin(time*1.81)) * tilt(-0.38),accent: 0xffedcd)
        }
        group(body) {
            sculpt(.jersey,Vec(0,-0.132,0),jacket)
            box(Vec(0,-0.095,0.265),Vec(0.148,0.458,0.076),bass ? .bone : trim,0.023)
            for side: Float in [-1,1] {
                box(Vec(side*0.125,0.004,0.242),Vec(0.105,0.321,0.047),bass ? trim : .ink,0.021,turn(side*0.34) * roll(-side*0.412))
                can(Vec(side*0.155,0.03,0.278),0.041,0.022,.brass,tilt(.pi/2))
            }
            if !bass {
                can(Vec(0,0.114,0),0.713,0.124,trim)
                sculpt(.sash,Vec(-0.259,0.116,0.09),trim,roll(-1.13 + 0.12*sin(time*4)*frame.motion) * tilt(0.21))
            }
        }
        let tiltHead = rest * (bass ? 0.23 : 0.20) + bob*1.6 - 0.146*lift - 0.15*moment.build + 0.049
        let yaw = look*0.686 + sin(time*1.19)*0.082 - rest*(bass ? 0.284 : 0.259)
        let nod = -sway*1.22 + direction * (0.037 + 0.087*moment.cue) + moment.snare*0.066
        let head = shift(shoulder + Vec(sway*0.27,0.501 - bob*0.41,0.01 - rest*0.05))
        group(head * turn(yaw*frame.motion) * tilt(tiltHead*frame.motion) * roll(nod*frame.motion)) {
            if bass { cat(frame,fur: fur,tune: rest) }
            else { fox(frame,fur: fur,cream: cream,accent: trim) }
        }
        let rotate = bass ? 0.298 + 0.451*rest : 0.34 + 0.21*lift
        let neck = rotate + (sway*0.52 + bob*0.73 + moment.cue * 0.17 + salute*0.164)*frame.motion
        let pivot = shoulder + Vec(-0.238*direction,-0.362,0.413)
        let instrument = shift(pivot) * turn(direction*0.079) * roll(neck*direction + (bass ? .pi : 0)) * tilt(-0.076*direction)
        let heel = instrument.point(Vec(-0.334,0,0))
        let join = instrument.point(Vec(0.278,direction*0.198,-0.024))
        let strap = Ink(bass ? 0xb77143 : 0x824034,.leather)
        func belt(_ start: Vec, _ end: Vec) {
            box((start+end)/2,Vec(0.077,distance(start,end)+0.024,0.043),strap,0.016,orient(end-start))
        }
        let shoulderLoop = body.point(Vec(direction*0.242,0.128,0.013))
        let elbow = body.point(Vec(-direction*0.302,0.004,-0.245))
        belt(join,shoulderLoop)
        belt(shoulderLoop,elbow)
        belt(elbow,heel)
        group(instrument) {
            strings(frame,bass: bass,direction: direction)
        }
        let tune = bass ? rest*(0.8 + 0.2*sin(time*5.7)) : 0
        let touch = bass ? moment.fret : 8.3 - (moment.pitch-0.46)*9.6 + moment.lead*3.3
        let press = Fingering.neck(max(0.54,touch-0.36),bass: bass)
        let slide = Vec(press,-0.059 * direction,0.103)
        let tuningPeg = Vec(1.089+0.051*tune,0.063,0.056)
        let fretHand = instrument.point(blend(slide,tuningPeg,rest * (bass ? 1 : 0)))
        let tone = (moment.string-1.5)*0.025
        let picking: Float = bass ? -(tone + 0.114*lick - 0.019) : -moment.strum * 0.137
        let pick = instrument.point(Vec(0.039-lick*0.088,picking,0.194))
        let cableHand = shoulder + Vec(-0.607 + idle*2.1,-0.208 + 0.106*sin(time*2.81),0.445)
        let wind = bass ? 0 : rest
        let pickHand = blend(pick,cableHand,wind)
        arm(from: body.point(Vec(direction*0.311,0.008,0)),to: fretHand,bend: Vec(direction,-1,0),width: 0.202,sleeve: jacket,paw: paw)
        arm(from: body.point(Vec(-direction*0.296,0.008,0)),to: pickHand,bend: Vec(-direction,0.13,0.412),width: 0.204,sleeve: jacket,paw: paw)
        let finger = fretHand + Vec(0,0.052,0.045)
        for digit in -1...1 {
            let position = finger + Vec(Float(digit)*0.041,0.016 - abs(Float(digit))*0.012,0)
            ball(position,Vec(0.049,0.106,0.054),paw,roll(neck*direction))
        }
        if bass {
            ball(pickHand+Vec(-0.047,-0.016,-0.02),Vec(0.077,0.087,0.098),cream)
        } else {
            put(.pick,pickHand+Vec(0.069,-0.031,-0.052),Vec(0.104,0.092,0.018),.bone,roll(moment.strum*0.27))
            let monitor = tilt(Monitor.angle)
            box(Monitor.center,Monitor.size,.rubber,0.045,monitor)
            box(Vec(0.391,0.089,0.799),Vec(0.639,0.14,0.025),Ink(0x504651,.speaker),0.007,monitor)
            box(Vec(0.59,0.097,0.824),Vec(0.144,0.023,0.012),trim,0.005,monitor)
        }
        let socket = instrument.point(Vec(-0.255,-direction*0.187,0.109))
        let jack = socket + Vec(-direction*0.064,-0.091,0.056)
        rod(socket,jack,0.039,.chrome)
        let joint = blend(Vec(-direction*0.755,0.021,0.779),pickHand,wind)
        let foot = bass ? StagePlan.cordEnd : Vec(-0.856,0.019,0.596)
        let cord = bass ? StagePlan.braid : Ink.rubber
        let gauge: Float = bass ? 0.036 : 0.025
        curve(jack,jack+Vec(-direction*0.137,-0.346,0.259),joint+Vec(direction*0.29,-wind*0.401,0.27),joint,gauge,cord,steps: 16)
        curve(joint,joint+Vec(-direction*0.192,-wind*0.42,0.088),foot+Vec(-direction*0.322,0,0.228),foot,gauge,cord)
        if !bass { curve(foot,foot+Vec(direction*0.17,0,-0.354),Vec(-direction*0.72,0.019,-0.632),Vec(0,0.019,-0.91),0.025,.rubber) }
    }

    private func strings(_ frame: BandFrame, bass: Bool, direction: Float) {
        let moment = frame.moment
        let enamel = Ink(bass ? 0x2dbfae : 0xe13332,.paint)
        let binding = Ink(0xffe4a1,.ceramic)
        let shape: Mesh = bass ? .bass : .guitar
        put(shape,.zero,Vec(0.686,0.603,0.126),enamel)
        put(shape,Vec(0,0,0.056),Vec(0.673,0.591,0.034),binding)
        put(shape,Vec(0,0,0.071),Vec(0.636,0.554,0.021),enamel)
        put(.pick,Vec(0.014,-0.037*direction,0.084),Vec(0.464,0.364,0.012),.bone,roll(direction*0.183))
        let nut = Fingering.neck(0,bass: bass)
        box(Vec(nut*0.5+0.06,0,0.041),Vec(nut-0.081,0.148,0.071),Ink(0xe2a153,.wood),0.029)
        box(Vec(nut*0.5+0.06,0,0.086),Vec(nut-0.084,0.132,0.029),Ink(0x552824,.wood),0.007)
        for fret in 0...19 {
            let position = Fingering.neck(Float(fret),bass: bass)
            box(Vec(position,0,0.102),Vec(fret == 0 ? 0.025 : 0.006,0.133,0.007),.chrome)
            if [3,5,7,9,12,15].contains(fret) {
                can(Vec(Fingering.neck(Float(fret)-0.5,bass: bass),0,0.105),0.025,0.003,.bone,tilt(.pi/2))
            }
        }
        box(Vec(nut+0.137,-0.011,0.03),Vec(0.293,0.154,0.081),bass ? binding : enamel,0.031,roll(-0.106))
        for index in 0..<(bass ? 4 : 6) {
            let side: Float = bass || index % 2 == 0 ? 1 : -1
            let pegX = nut + 0.049 + (bass ? Float(index)*0.058 : Float(index/2)*0.083)
            let point = Vec(pegX,side*0.05-0.014,0.077)
            can(point,0.032,0.043,.chrome,tilt(.pi/2))
            rod(point-axisZ*0.036,point+Vec(0,side*0.067,-0.036),0.023,.steel)
            ball(point+Vec(0,side*0.068,-0.036),Vec(0.044,0.041,0.064),.chrome)
            if detail > 0.7 || bass {
                let slot = (Float(index) - (bass ? 1.5 : 2.5)) * (bass ? 0.025 : 0.016)
                let offset = bass ? 0 : moment.bend*0.016
                rod(Vec(-0.234,slot,0.119),Vec(0.436,slot+offset,0.116),bass ? 0.005 : 0.003,.chrome)
                rod(Vec(0.436,slot+offset,0.116),Vec(nut,slot,0.114),bass ? 0.005 : 0.003,.chrome)
                rod(Vec(nut,slot,0.114),point,0.004,.chrome)
            }
        }
        for offset: Float in [-0.228,-0.116,0.104] {
            box(Vec(offset,0,0.102),Vec(0.061,0.172,0.027),offset < -0.2 ? .chrome : .ink,0.009)
        }
        for index in 0...2 {
            can(Vec(-0.147+Float(index)*0.071,-direction*0.184,0.098),0.044,0.054,.brass,tilt(.pi/2))
        }
        put(.star,Vec(-0.199,0.17*direction,0.086),Vec(0.109,0.109,0.01),binding,roll(0.20))
    }
}

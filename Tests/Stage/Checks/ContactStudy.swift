import Foundation
import simd

struct Touch {
    let stroke: Strike
    let time: Double
    let miss: Double
    let tick: Int
}

struct TouchStudy {
    let run: AnalysisRun
    let truth: [ReferenceHit]
    let rate: Double
    let title: String
    let beats: [Double]

    init(_ mix: FixtureMix, title: String) {
        run = AnalysisRun(samples: mix.pcm,sampleRate: mix.rate)
        truth = mix.hits.sorted { $0.time < $1.time }
        rate = mix.rate
        beats = mix.beats
        self.title = title
    }

    init() throws {
        let path = URL(fileURLWithPath: ".work/music/events.json")
        let labels = try JSONDecoder().decode(SoundcheckReference.self,from: Data(contentsOf: path))
        let (samples,rate) = try readMono("Resources/Soundcheck.wav")
        precondition(labels.totalFrames == samples.count && Double(labels.sampleRate) == rate)
        run = AnalysisRun(samples: samples,sampleRate: rate)
        truth = labels.hits.sorted { $0.time < $1.time }
        beats = labels.beats
        self.rate = rate
        title = "lastLight"
    }

    func measurements(causal: Bool, advanced: Bool, fps: Double, trace: URL? = nil,
                      observed: [PresentationTick]? = nil, matchedTrace: URL? = nil) throws -> AnalysisMetrics {
        let show = Show(live: causal,options: advanced ? .standard : .standard.subtracting(.limbs),retention: nil)
        let frames = run.frames
        var index = 0
        if !causal { show.append(frames,finished: true) }
        let renderer = SetBuilder()
        var touches: [Double:Touch] = [:]
        var encounters = 0
        var gripError: Float = 0
        var reach: Float = 0
        var csv = "frame,seconds,limb,voice,detected,scheduled,forecast,gap_mm,tip_x,tip_y,tip_z\n"
        let count = observed?.count ?? Int((run.duration+0.2)*fps)
        for tick in 0..<count {
            let time = observed?[tick].visual ?? (Double(tick)+0.313) / fps
            if causal {
                let limit = floor(time * rate / 512)*512/rate
                let previous = index
                while index < frames.count && frames[index].time <= limit { index += 1 }
                if index > previous { show.append(Array(frames[previous..<index]),finished: index == frames.count) }
            }
            var frame = show.sample(at: time,clock: observed?[tick].clock)
            if fps == 30 { frame.dwell = 1 / 60 }
            let left = frame.stick(.left)
            let right = frame.stick(.right)
            if left.grip.x > right.grip.x || distance(left.grip,right.grip) < 0.158 {
                encounters += 1
                if advanced && fps == 60 && CommandLine.arguments.contains("--verbose") {
                    print(title,time,causal,left.grip,right.grip,frame.left,frame.right)
                }
            }
            for limb in [Limb.left,.right] {
                let pose = limb == .left ? left : right
                gripError = max(gripError,abs(distance(pose.grip,pose.tip)-0.478))
                reach = max(reach,distance(pose.grip,Vec(limb.side*0.305,1.061,-0.265)))
            }
            let candidates = [frame.left,frame.right,frame.pedal].flatMap { [$0.previous,$0.next] }.compactMap { $0 }
                .filter { abs(time-$0.contact) < 0.032 }
            if candidates.isEmpty { continue }
            renderer.reset()
            renderer.drummer(frame)
            let beads = renderer.batches[Mesh.bead.rawValue]
            let tips = beads.filter { abs(length($0.model.columns.0)-0.033) < 0.0001 && $0.color == Ink.bone.color }
            let felt = beads.first { abs(length($0.model.columns.0)-0.095) < 0.0001 && $0.color == Ink.bone.color }
            precondition(tips.count == 2 && felt != nil,"Rendered drum geometry missing")
            for strike in candidates {
                let limb = strike.limb
                let tip = limb == .pedal ? felt!.model.origin : tips[limb.rawValue].model.origin
                let gap: Float
                if limb == .pedal {
                    gap = abs(0.2755-tip.z-0.0475)
                } else {
                    if limb == .left { precondition(distance(tip,left.tip) < 0.0001) }
                    else { precondition(distance(tip,right.tip) < 0.0001) }
                    let origin = Kit.surface(strike.voice)
                    var top = origin.y
                    if [.hat,.openHat,.crash].contains(strike.voice) {
                        let diameter: Float = strike.voice == .crash ? 0.64 : 0.458
                        let cymbal = renderer.batches[Mesh.cymbal.rawValue].first { distance($0.model.origin,origin) < 0.0001 }!
                        let local = cymbal.model.inverse.point(tip)
                        let ratio = hypotf(local.x,local.z)
                        let profile = 0.04 - (ratio-0.13) * (0.28/0.37)
                        top = cymbal.model.point(Vec(local.x,profile,local.z)).y
                        if ratio > 0.51 { top -= (ratio-0.5)*diameter }
                    }
                    let expected = Vec(strike.aim.x,top+0.0165,strike.aim.z)
                    gap = distance(expected,tip)
                }
                let error = Double(gap)*1000
                if trace != nil {
                    csv += "\(tick),\(time),\(limb),\(strike.voice.rawValue),\(strike.detected),\(strike.contact),\(strike.forecast),\(error),\(tip.x),\(tip.y),\(tip.z)\n"
                }
                if let prior = touches[strike.contact + Double(limb.rawValue)*1000],
                   prior.miss < error - 0.01 || (abs(prior.miss-error) <= 0.01 && abs(prior.time-strike.contact) < abs(time-strike.contact)) { continue }
                touches[strike.contact + Double(limb.rawValue)*1000] = Touch(stroke: strike,time: time,miss: error,tick: tick)
            }
        }
        if let trace { try csv.write(to: trace,atomically: true,encoding: .utf8) }
        let paths = show.planner.limbs.flatMap { $0 }
        let rendered = touches.values.filter { $0.miss <= 6 }.sorted { $0.time < $1.time }
        var conflicts = 0
        for track in show.planner.limbs {
            for (prior,next) in zip(track,track.dropFirst()) {
                let minimum: Float = prior.limb == .pedal ? 0.072 : 0.078 + 0.063 * distance(prior.aim,next.aim)
                if Float(next.contact-prior.contact) < minimum { conflicts += 1 }
            }
        }
        var result = score(rendered)
        if let observed {
            let estimated = rendered.map { contact in
                Touch(stroke: contact.stroke,time: observed[contact.tick].playheadAtDisplay,miss: contact.miss,tick: contact.tick)
            }
            result["estimatedAtDisplay"] = score(estimated)
            if let matchedTrace {
                var log = "frame,voice,hand,detected,planned,visual,estimatedSongAtPresentation,gapMM\n"
                for contact in estimated {
                    let tick = observed[contact.tick]
                    let note = contact.stroke
                    log += "\(tick.number),\(note.voice.rawValue),\(note.limb),\(note.detected),\(note.contact),\(tick.visual),\(contact.time),\(contact.miss)\n"
                }
                try log.write(to:matchedTrace,atomically:true,encoding:.utf8)
            }
        }
        result["geometryMiss"] = paths.count - rendered.count
        result["planned"] = paths.count
        result["skipped"] = show.planner.skipped
        result["unconfirmedForecasts"] = paths.filter { !$0.confirmed }.count
        result["impossibleRecovery"] = conflicts
        result["gripOverlapFrames"] = encounters
        result["maxReachMM"] = roundedMetric(Double(reach)*1000)
        result["stickLengthErrorMM"] = roundedMetric(Double(gripError)*1000)
        result["medianGapMM"] = percentile(touches.values.map(\.miss),0.50)
        result["p95GapMM"] = percentile(touches.values.map(\.miss),0.95)
        result["fps"] = fps
        return result
    }

    func score(_ contacts: [Touch]) -> AnalysisMetrics {
        var possibilities: [(Double,Int,Int)] = []
        for (index,hit) in truth.enumerated() {
            for (position,contact) in contacts.enumerated() where contact.stroke.voice == hit.voice {
                let error = abs(contact.time-hit.time)
                let sourceError = abs(contact.stroke.detected-hit.time)
                if error < 0.126 && sourceError <= 0.045 { possibilities.append((sourceError,index,position)) }
            }
        }
        var matched = Set<Int>()
        var assigned = Set<Int>()
        var errors: [Double] = []
        var estimated: [Double] = []
        var reactive: [Double] = []
        var steady: [Double] = []
        let lock = (run.rhythm(beats)["lockSeconds"] as? Double).map { $0 + (beats.first ?? 0) }
        for (_,index,position) in possibilities.sorted(by: { $0.0 < $1.0 }) {
            if matched.contains(index) || assigned.contains(position) { continue }
            matched.insert(index)
            assigned.insert(position)
            let contact = contacts[position]
            let hit = truth[index]
            let bias = (contact.time-hit.time)*1000
            errors.append(bias)
            if contact.stroke.forecast { estimated.append(bias) } else { reactive.append(bias) }
            if let lock, hit.time > lock, beats.contains(where: { abs($0-hit.time) < 0.018 }) { steady.append(bias) }
        }
        var result = errorSummary(errors)
        result["expected"] = truth.count
        result["missed"] = truth.count - errors.count
        result["extra"] = contacts.count - errors.count
        result["unmatchedForecasts"] = contacts.enumerated().filter { !assigned.contains($0.offset) && $0.element.stroke.forecast }.count
        result["forecast"] = errorSummary(estimated)
        result["notForecast"] = errorSummary(reactive)
        result["lockedDownstrokes"] = errorSummary(steady)
        var byVoice: AnalysisMetrics = [:]
        for voice in DrumVoice.allCases {
            let expected = truth.filter { $0.voice == voice }.count
            let observed = contacts.filter { $0.stroke.voice == voice }.count
            let count = matched.filter { truth[$0].voice == voice }.count
            if expected > 0 || observed > 0 {
                byVoice[voice.rawValue] = ["expected":expected,"observed":observed,"matches":count,
                                          "precision":fraction(count,observed),"recall":fraction(count,expected)] as AnalysisMetrics
            }
        }
        result["byVoice"] = byVoice
        return result
    }
}

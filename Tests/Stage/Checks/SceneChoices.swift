import Foundation

struct SceneChoices {
    let seed: UInt64

    private func tally(_ label: String, _ samples: [Float], rate: Double, options: Experiments = .standard) -> AnalysisMetrics {
        let track = AnalysisRun(samples:samples,sampleRate:rate,chunks:[128,512,367,1024,384,441])
        let show = Show(options:options,retention:nil)
        show.append(track.frames,finished:true)
        var previous = Moment()
        var chapters: [AnalysisMetrics] = []
        var openings: [Double] = []
        var cities: [Double] = []
        var peaks: [Double] = []
        var maxStar: Float = 0
        var maxOverlap: Float = 0
        var maxLayer: Float = 0
        var citySeconds = 0.0
        var motion: Float = 0
        var steps = 0
        var singing = 0
        var hands = 0
        var returnTime: Double?
        for moment in show.moments {
            let time = moment.time
            for parameter in [moment.stars,moment.arena,moment.build,moment.ready,moment.cue,moment.step] {
                precondition((0...1).contains(parameter))
            }
            if moment.chapter != previous.chapter {
                chapters.append(["at":roundedMetric(time),"chapter":moment.chapter.rawValue])
                if moment.chapter == .peak { peaks.append(roundedMetric(time)) }
            }
            if previous.stars < 0.5 && moment.stars >= 0.5 { cities.append(roundedMetric(time)) }
            if previous.arena < 0.5 && moment.arena >= 0.5 { openings.append(roundedMetric(time)) }
            if previous.arena >= 0.05 && moment.arena < 0.05 { returnTime = time }
            if moment.stars >= 0.5 { citySeconds += time-previous.time }
            if moment.step > 0.5 { steps += 1 }
            if moment.voice > 0.08 { singing += 1 }
            if moment.fingers > 0.3 { hands += 1 }
            maxStar = max(maxStar,moment.stars)
            maxLayer = max(maxLayer,moment.harmony)
            maxOverlap = max(maxOverlap,min(moment.stars,moment.arena))
            motion = max(motion,abs(moment.arena-previous.arena),abs(moment.stars-previous.stars))
            previous = moment
        }
        let count = show.moments.count
        let power = samples.reduce(0.0) { $0+Double($1)*Double($1) } / Double(samples.count)
        print("Choice",label,"peak",peaks,"city",cities,"end",previous.chapter.rawValue,"voice",singing,"step",steps)
        var report: AnalysisMetrics = ["chapters":chapters,"peakSeconds":peaks,"arenaHalfOpen":openings,"cityHalfOpen":cities,
            "duration":roundedMetric(track.duration),"dBFS":roundedMetric(10*log10(max(1e-12,power))),
            "maxCity":roundedMetric(Double(maxStar)),"maxOverlap":roundedMetric(Double(maxOverlap)),
            "maxTravelPerHop":roundedMetric(Double(motion)),"citySeconds":roundedMetric(citySeconds),"maxLayers":roundedMetric(Double(maxLayer)),
            "leadFraction":fraction(steps,count),"voiceFraction":fraction(singing,count),"keysFraction":fraction(hands,count),
            "finalArena":roundedMetric(Double(previous.arena)),"finalCity":roundedMetric(Double(previous.stars)),"drumHits":track.hits.count]
        if let returnTime { report["lastArenaBelowFivePercent"] = roundedMetric(returnTime) }
        return report
    }

    func measure() throws -> AnalysisMetrics {
        let (band,rate) = try readMono("Resources/Soundcheck.wav")
        let (rain,rainRate) = try readMono("Resources/AfterRain.wav")
        precondition(rate == rainRate)
        func mark(_ time: Double) -> Int { Int((time*rate).rounded()) }
        func silence(_ duration: Double) -> [Float] { Array(repeating:0,count:mark(duration)) }
        var report: AnalysisMetrics = [:]
        func add(_ label: String,_ samples: [Float],options: Experiments = .standard) {
            report[label] = tally(label,samples,rate:rate,options:options)
        }
        let quiet = rain.map { $0*0.073 }
        let gain = 0.96/(rain.map(abs).max() ?? 1)
        add("lastLight",band)
        add("afterRain",rain)
        add("withoutRoof",rain,options:.standard.subtracting(.rooftop))
        add("delicate",quiet)
        add("loudSparse",rain.map { $0*gain })
        let busy = Array(band[mark(33.4)..<mark(49.4)])
        add("quietDense",busy.map { $0*0.026 } + silence(7))
        let groove = Array(band[mark(5.4)..<mark(13.4)])
        let low = groove.map { $0*0.23 }
        let high = groove.map { $0*1.35 }
        add("gainStep",low + low + high + high + silence(7))
        var crossfade = Array(rain.prefix(mark(16)))
        let start = mark(5.4)
        let blendLength = mark(8)
        for offset in 0..<blendLength {
            let fraction = ease(Float(offset)/Float(blendLength))
            crossfade.append(blend(rain[mark(16)+offset],band[start+offset],fraction))
        }
        crossfade.append(contentsOf:band[(start+blendLength)...])
        add("eightSecondCrossfade",crossfade)
        add("abruptSilence",Array(band.prefix(mark(36))) + silence(8))
        add("twice",band+band)
        var randomizer = FixtureNoise(state:seed)
        for index in 1...3 {
            let offset = mark(21 + 18*randomizer.next())
            add("skip\(index)",Array(band.dropFirst(offset)))
            report["skip\(index)Seconds"] = roundedMetric(Double(offset)/rate)
        }
        for (label,arrivals,roofs) in [("lastLight",1,0),("twice",2,0),("afterRain",0,1),("delicate",0,1),
                                      ("loudSparse",0,1),("quietDense",0,0),("gainStep",0,0),("withoutRoof",0,0),
                                      ("eightSecondCrossfade",1,1),("abruptSilence",1,0)] {
            let measurements = report[label] as! AnalysisMetrics
            precondition((measurements["peakSeconds"] as! [Double]).count == arrivals,label)
            precondition((measurements["cityHalfOpen"] as! [Double]).count == roofs,label)
            precondition((measurements["finalArena"] as! Double) < 0.04,label)
            precondition((measurements["maxOverlap"] as! Double) < 0.08,label)
        }
        return report
    }
}

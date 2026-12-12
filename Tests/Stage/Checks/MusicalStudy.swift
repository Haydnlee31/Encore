import Foundation

struct MusicalStudy {
    let kit: AnalysisFixtures

    private func arrangement(_ order: String, change: String) -> FixtureMix {
        let tempo: Double = kit.variation ? 134 : 120
        let beat = 60 / tempo
        let length = Double(12 + order.count * 16) * beat + 1.9
        var mix = FixtureMix(rate: 44_100,seconds: length,seed: kit.seed)
        let tunes: [Character: [Int]] = ["I":[4,4,4,4,4,4,4,4],"A":[0,0,3,7,5,3,5,10],"B":[9,7,9,2,11,9,7,6],
                                         "C":[8,5,6,0,1,0,6,9],"X":[0,0,6,7,5,3,11,10]]
        let root: Double = kit.variation ? 51.913 : 55.0
        for index in 0..<(12 + order.count * 16) {
            let section = index < 12 ? -1 : (index-12)/16
            let name: Character = section < 0 ? "I" : Array(order)[section]
            let position = (index + 4) % 8
            let gain: Double = section >= 2 && change == "gain" ? 0.39 : 1
            let time = 0.32 + Double(index) * beat
            mix.beats.append(time)
            mix.drum(index%2 == 0 ? .kick : .snare,at: time,gain: gain * 0.7)
            mix.drum(.hat,at: time + beat * 0.50,gain: gain * 0.62)
            if section >= 2 && change == "percussion" {
                mix.drum(.hat,at: time + beat * 0.75,gain: gain * 0.55)
                if position == 3 { mix.drum(.tomLow,at: time + beat * 0.25,gain: gain * 0.57) }
            }
            guard section >= 0 else { continue }
            let pitch = root * exp2(Double(tunes[name]![position])/12)
            mix.note(.bass,at: time+0.011,duration: beat * 0.87,frequency: pitch,gain: gain * 0.145)
            mix.note(name == "B" ? .guitar : .keys,at: time+0.009,duration: beat * 0.92,frequency: 4*pitch,gain: gain * 0.17)
        }
        mix.mixRoom()
        return mix
    }

    private func repeatCheck(_ order: String, change: String = "plain") -> AnalysisMetrics {
        let mix = arrangement(order,change: change)
        let audio = AnalysisRun(samples: mix.pcm,sampleRate: mix.rate)
        let beat = mix.beats[1]-mix.beats[0]
        let clips = Array(order)
        var result: AnalysisMetrics = [:]
        for (mode,options) in [("memory",Experiments.standard),("without",Experiments.standard.subtracting(.memory))] {
            var director = Direction()
            var matches = Set<Int>()
            var falseMatches = 0
            var events: [AnalysisMetrics] = []
            var movement: Float = 0
            for feature in audio.frames {
                let prior = director.moment
                let now = director.update(feature,options: options)
                movement = max(movement,now.cue)
                guard now.motif != prior.motif || now.repeatCount != prior.repeatCount else { continue }
                let section = Int(floor(((feature.time - mix.beats[12])/beat - 3.5) / 16))
                let start = mix.beats[12] + Double(section * 16)*beat
                let name = clips.indices.contains(section) ? String(clips[section]) : "intro"
                let earlier = clips.indices.contains(section) && clips.prefix(section).contains(clips[section])
                if now.repeatCount > 0 {
                    if earlier { matches.insert(section) } else { falseMatches += 1 }
                }
                events.append(["seconds":roundedMetric(feature.time),"part":name,"index":section,
                               "elapsed":roundedMetric(feature.time-start),"returns":now.repeatCount,"motif":roundedMetric(Double(now.motif))])
            }
            result[mode] = ["matchedReturns":matches.count,"falseCalls":falseMatches,"events":events,
                            "peakCue":roundedMetric(Double(movement))] as AnalysisMetrics
            if mode == "memory" { print(order,change,matches.count,falseMatches) }
            else { precondition(events.isEmpty) }
        }
        result["expectedReturns"] = order.count-Set(order).count
        result["secondsPerSection"] = roundedMetric(beat*16)
        return result
    }

    private func bassCheck() -> AnalysisMetrics {
        let (mix,notes) = kit.melody(.bass)
        let audio = AnalysisRun(samples: mix.pcm,sampleRate: mix.rate)
        var director = Direction()
        let output = audio.frames.map { director.update($0,options: .standard) }
        var moves: [AnalysisMetrics] = []
        var correct = 0
        var transitions: [Double] = []
        var lastFret = 5
        var travel = 0
        for note in notes {
            let midi = Int((69+12*log2(note.frequency/440)).rounded())
            let samples = output.filter { $0.time >= note.time && $0.time < note.time + note.duration }
            func played(_ moment: Moment) -> Int {
                Fingering.tuning[Int(moment.string.rounded())] + Int(moment.fret.rounded())
            }
            let action = samples.filter { $0.time-note.time > 0.36 }
            let chosen = action.last!
            let fretted = played(chosen)
            let fret = Int(chosen.fret.rounded())
            if midi == fretted { correct += 1 }
            if let settled = samples.first(where: { played($0) == midi && $0.feature.bassHz > 0 }) {
                transitions.append((settled.time-note.time)*1000)
            }
            travel += abs(fret-lastFret)
            lastFret = fret
            moves.append(["expected":midi,"played":fretted,"fret":fret,"string":Int(chosen.string.rounded()),
                          "stableFraction":fraction(action.filter { played($0) == midi }.count,action.count)])
        }
        print("Clean bass",correct,"of",moves.count,"fret travel",travel)
        return ["matches":correct,"positions":moves,"fretTravel":travel,"firstCorrectMs":errorSummary(transitions)]
    }

    func run() -> AnalysisMetrics {
        ["seed":kit.seed,"ABAB":repeatCheck("ABAB"),"ABABC":repeatCheck("ABABC"),"ABC":repeatCheck("ABC"),
         "ABX":repeatCheck("ABX"),"gain":repeatCheck("ABAB",change:"gain"),
         "percussion":repeatCheck("ABABAB",change:"percussion"),"bass":bassCheck()]
    }
}

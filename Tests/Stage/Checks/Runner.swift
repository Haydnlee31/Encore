import Foundation

func save(_ object: AnalysisMetrics, to output: String) throws {
    var data = try JSONSerialization.data(withJSONObject: object,options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
    data.append(10)
    try data.write(to: URL(fileURLWithPath: output),options: .atomic)
}

@main struct PerformanceChecks {
    static func main() throws {
        let args = CommandLine.arguments
        if args.contains("--presentation") { try checkPresentations(); return }
        let basic = args.contains("--pilot")
        let seed: UInt64 = basic ? 0x53D9 : 0x21C7F5
        let kit = AnalysisFixtures(seed: seed,variation: !basic)
        let output = basic ? ".work/performance" : "Evidence"
        if !args.contains("--contacts") && !args.contains("--music") {
            try save(StreamStudy(seed:seed).measure(),to: output+"/stream.json")
        }
        if args.contains("--stream") { return }
        if !args.contains("--contacts") && !args.contains("--scenes") {
            try save(MusicalStudy(kit: kit).run(),to: output+"/musical.json")
        }
        if args.contains("--music") { return }
        var studies = [try TouchStudy()]
        if !args.contains("--contacts") {
            let stage = try StageStudy(soundcheck: studies[0],kit: kit)
            try save(try stage.measurements(),to: output+"/stage.json")
        }
        if args.contains("--scenes") { return }
        for tempo: Double in basic ? [120] : [60,90,120,150,180] {
            studies.append(TouchStudy(kit.groove("steady",tempo: tempo,rate: 48_000),title: "steady\(Int(tempo))"))
        }
        for name in ["roll","flams","doubleKick","toms","stops","kickOnly"] {
            studies.append(TouchStudy(kit.challenge(name),title: name))
        }
        studies.append(TouchStudy(kit.groove("offbeats",tempo: 139,rate: 44_100),title: "offbeats"))
        studies.append(TouchStudy(kit.maskedFill(),title: "masked"))
        var result: AnalysisMetrics = ["seed":seed,"toleranceMM":6,"maximumMatchMs":126,"sourceToleranceMs":45,"packetFrames":512]
        for study in studies {
            var records: AnalysisMetrics = [:]
            for (name,causal,advanced,fps) in [("local",false,true,60.0),("basic",false,false,60.0),
                                               ("causal",true,true,60.0),("reactive",true,false,60.0),
                                               ("companion",false,true,30.0)] {
                let trace = study.title == "lastLight" && name == "local" ? URL(fileURLWithPath: ".work/performance/contacts.csv") : nil
                let report = try study.measurements(causal: causal,advanced: advanced,fps: fps,trace: trace)
                if advanced {
                    precondition(report["impossibleRecovery"] as? Int == 0)
                    precondition(report["stickLengthErrorMM"] as? Double == 0)
                    precondition((report["p95GapMM"] as? Double ?? 100) < 2)
                    if study.title == "lastLight" {
                        precondition((report["count"] as? Int ?? 0) > 310)
                        precondition(report["gripOverlapFrames"] as? Int == 0)
                    }
                }
                records[name] = report
                if name == "local" || name == "causal" {
                    let keys = ["expected","planned","count","extra","medianAbsoluteMs","p95AbsoluteMs","p95GapMM","gripOverlapFrames"]
                    print("\(study.title) \(name) "+keys.map { String(describing: report[$0]!) }.joined(separator:" "))
                }
            }
            result[study.title] = records
        }
        try save(result,to: basic ? ".work/performance/pilot.json" : "Evidence/contact.json")
    }
}

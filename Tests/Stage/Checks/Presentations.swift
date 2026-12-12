import Foundation

struct PresentationTick {
    let number: Int
    let playhead: Double
    let visual: Double
    let clock: Float
    let stamp: Double
    let offset: Double
    let playheadAtDisplay: Double
    let outputLatencyMS: Double

    init(_ line: Substring) throws {
        let columns = line.split(separator:",")
        guard columns.count == 12, let frame = Int(columns[0]), let host = Double(columns[1]),
              let audio = Double(columns[2]), let pose = Double(columns[3]), let adjustment = Double(columns[4]),
              let latency = Double(columns[7]), let phase = Float(columns[9]), let present = Double(columns[10])
        else { throw SourceIssue("Unexpected timeline format; rebuild the app.") }
        number = frame
        playhead = audio
        visual = pose
        clock = phase
        stamp = present
        offset = adjustment
        playheadAtDisplay = audio + present - host
        outputLatencyMS = latency
    }
}

func checkPresentations() throws {
    let study = try TouchStudy()
    var summary: AnalysisMetrics = [
        "method":"Reconstruct contact geometry at visual times of presented local frames. Extrapolate the output-latency-adjusted playhead from draw start to CAMetalDrawable.presentedTime. No microphone, screen capture, or external clock.",
        "missingData":"Reject absent or stale callbacks. Partial coverage counts against recall."
    ]
    for (label,fps) in [("concert",60.0),("companion",30.0),("advance",60.0)] {
        let csv = try String(contentsOfFile:".work/presentation/\(label).csv",encoding:.utf8)
        let entries = try csv.split(separator:"\n").dropFirst().map(PresentationTick.init)
        var previous = 0.0
        let valid = entries.filter { sample in
            guard sample.stamp > previous else { return false }
            previous = sample.stamp
            return true
        }
        var info: AnalysisMetrics = ["callbacks":entries.count,"presented":valid.count,"targetFPS":fps]
        if let first = valid.first, let last = valid.last {
            info["firstSongSecond"] = roundedMetric(first.playhead)
            info["lastSongSecond"] = roundedMetric(last.playhead)
            info["offsetMS"] = first.offset * 1000
            info["outputLatencyMS"] = roundedMetric(first.outputLatencyMS)
            info["observedPoseLeadMS"] = errorSummary(valid.map { ($0.visual - $0.playheadAtDisplay) * 1000 })
            let trace = label == "concert" ? URL(fileURLWithPath:"Evidence/presented-contacts.csv") : nil
            info["contacts"] = try study.measurements(causal:false,advanced:true,fps:fps,observed:valid,matchedTrace:trace)
        }
        summary[label] = info
        print("\(label): \(valid.count)/\(entries.count) usable display callbacks")
    }
    try save(summary,to:"Evidence/presentation.json")
}

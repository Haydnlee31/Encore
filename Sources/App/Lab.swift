import AppKit
import MetalKit

final class Lab {
    let args: Arguments
    let show: Show
    let decoder: Decoder
    let settings: ShowSettings

    private func report(_ line: String) {
        let destination = args.has("--raw") ? FileHandle.standardError : FileHandle.standardOutput
        destination.write(Data((line+"\n").utf8))
    }

    init(_ args: Arguments) throws {
        self.args = args
        var settings = ShowSettings()
        settings.camera = args.value("--shot").flatMap { name in Shot.allCases.first(where: { String(describing: $0) == name }) }
        settings.reducedMotion = args.has("--reduced")
        settings.gentleLighting = args.has("--gentle")
        settings.contactStudy = args.has("--contacts")
        settings.companion = args.has("--companion")
        settings.transparent = args.has("--transparent")
        settings.options = Experiments(rawValue: Int(args.number("--options",Double(Experiments.standard.rawValue))))
        settings.crowd = Int(args.number("--crowd",1))
        self.settings = settings
        show = Show(live: args.has("--causal"),options: settings.options,retention: nil)
        decoder = try Decoder(url: args.file,tail: 0)
        let limit = min(480,args.number("--limit",180))
        let start = CACurrentMediaTime()
        while !decoder.finished && show.duration < limit { show.append(try decoder.read(),finished: decoder.finished) }
        report(String(format:"%.3fs of %.0f Hz PCM analyzed in %.3fs · %d scheduled · %d skipped",show.duration,decoder.sampleRate,CACurrentMediaTime() - start,show.planner.sequence,show.planner.skipped))
    }

    func run() throws {
        if let output = args.value("--trace") { try trace(output) }
        let raw = args.has("--raw")
        guard args.has("--render") || args.has("--bench") || raw else { return }
        guard !raw || isatty(STDOUT_FILENO) == 0 else { throw SourceIssue("Pipe --raw BGRA frames to an encoder.") }
        guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.unavailable("No Metal GPU") }
        let renderer = try StageRenderer(device: device,shader: Assets.shader,samples: Int(args.number("--msaa",4)))
        let width = max(64,min(4096,Int(args.number("--width",1280))))
        let height = max(64,min(4096,Int(args.number("--height",720))))
        let target = try renderer.target(width: width,height: height)
        let theater = Theater()
        let aspect = Float(width) / Float(height)
        let milliseconds = Sampler()
        let gpu = Sampler()
        let lenses: [Lens] = (args.value("--lenses") ?? "").split(separator: ";").compactMap { line in
            let numbers = line.split(separator: ",").compactMap { Float($0) }
            guard numbers.count == 7, numbers.allSatisfy(\.isFinite), (0.12...2.21).contains(numbers[6]) else { return nil }
            let eye = Vec(numbers[0],numbers[1],numbers[2])
            let target = Vec(numbers[3],numbers[4],numbers[5])
            guard simd_length(simd_cross(target-eye,axisY)) > 0.01 else { return nil }
            return Lens(eye: eye,target: target,fov: numbers[6])
        }
        let start = args.number("--from",0)
        let end = args.number("--to",show.duration)
        let times: [Double]
        if lenses.count > 1 || (lenses.count == 1 && !args.has("--bench")) {
            times = Array(repeating: start,count: lenses.count)
        } else if args.has("--bench") {
            let count = min(180000,max(1,Int(args.number("--bench",600))))
            times = (0..<count).map { start + Double($0) * (end-start) / Double(count) }
        } else {
            times = (args.value("--times") ?? "0,6,14,21,30,35,50,60").split(separator: ",").compactMap { Double($0) }
        }
        if let directory = args.value("--render") { try FileManager.default.createDirectory(atPath: directory,withIntermediateDirectories: true) }
        for (index,time) in times.enumerated() {
            try autoreleasepool {
                let mark = CACurrentMediaTime()
                let frame = show.sample(at: time)
                theater.compose(frame,settings: settings,aspect: aspect)
                if args.has("--mascot") {
                    theater.set.reset()
                    theater.set.group(StagePlan.drums) { theater.set.drummer(frame,withKit:false) }
                }
                let lens = lenses.count > 1 ? lenses[index] : (lenses.first ?? theater.lens)
                try renderer.render(theater.set,lens: lens,lighting: theater.lighting,into: target) { cost in gpu.add(cost) }
                milliseconds.add((CACurrentMediaTime()-mark) * 1000)
                if raw { try FileHandle.standardOutput.write(contentsOf:packedFrame(target)) }
                if let directory = args.value("--render") {
                    let name = String(format:"%03d-%.3f.png",index,time)
                    let image = try imageFromTexture(target)
                    let path = URL(fileURLWithPath: directory).appendingPathComponent(name)
                    try NSBitmapImageRep(cgImage: image).representation(using: .png,properties: [:])?.write(to: path)
                    report("\(name) · \(frame.moment.chapter.rawValue) · \(renderer.instances) instances")
                }
            }
        }
        report("\(device.name), \(width)×\(height) \(renderer.samples)×MSAA\nOffscreen ms: \(milliseconds.report())\nGPU ms: \(gpu.report())")
    }

    func trace(_ path: String) throws {
        var csv = "seconds,chapter,rms,loudness,bpm,phase,confidence,low,mid,high,flux,bass,guitar,keys,voice,kick,snare,force,build,arena,stars,anticipation,powerFast,powerBody,powerSlow,density,airHits,events,shot,harmony,lead,step,cueAge,repeats,motif\n"
        var observer = Direction()
        var previous = Chapter.idle
        var previousShot = Shot.house
        var traveling = false
        for (index,moment) in show.moments.enumerated() {
            let audio = moment.feature
            _ = observer.update(audio,options: settings.options)
            let diagnostics = observer.metrics
            let changed = previous != moment.chapter
            if changed { report(String(format:"%7.3f  ",moment.time) + moment.chapter.rawValue); previous = moment.chapter }
            let cut = previousShot != moment.cut.shot
            if (moment.cut.ride != nil) != traveling {
                traveling.toggle()
                report(String(format:"%7.3f  ",moment.time)+(traveling ? "→ Cable" : "→ Wide"))
            }
            if cut { report(String(format:"%7.3f  → ",moment.time)+moment.cut.shot.rawValue); previousShot = moment.cut.shot }
            if index % 10 != 0 && audio.hits.isEmpty && !changed && !cut { continue }
            let values: [Float] = [audio.rms,audio.loudness,Float(audio.bpm),Float(audio.phase),audio.confidence,
                audio.low,audio.mid,audio.high,audio.flux,moment.bass,moment.guitar,moment.keys,moment.voice,
                moment.kick,moment.snare,moment.force,moment.build,moment.arena,moment.stars,
                diagnostics.trend,diagnostics.fast,diagnostics.body,diagnostics.slow,diagnostics.hits,diagnostics.high]
            let row = values.map { String(format:"%.4f",$0) }.joined(separator:",")
            let events = audio.hits.map { $0.voice.rawValue }.joined(separator:"|")
            let control = [moment.harmony,moment.lead,moment.step,moment.cueAge,Float(moment.repeatCount),moment.motif]
            let extra = control.map { String(format:"%.4f",$0) }.joined(separator:",")
            csv += String(format:"%.5f,",audio.time) + moment.chapter.rawValue + "," + row + "," + events + ",\(moment.cut.shot)," + extra + "\n"
        }
        try csv.write(toFile: path,atomically: true,encoding: .utf8)
    }
}

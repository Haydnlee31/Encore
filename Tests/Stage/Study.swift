import AppKit
import MetalKit

@main struct Study {
    static func main() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.unavailable("No GPU") }
        let gpu = try StageRenderer(device: device,shader: URL(fileURLWithPath: "Resources/Velvet.metal"))
        let target = try gpu.target(width: 960,height: 620)
        let scene = SetBuilder()
        let analyzer = MusicAnalyzer(sampleRate: 48000)
        var planner = StickPlanner(live: false)
        let samples = (0..<(48000 * 6)).map { index -> Float in
            let age = Float(index % 24000) / 48000
            if index / 24000 % 2 == 0 { return 0.73 * sin(tau * (55 * age - 0.9 * exp(-110 * age))) * exp(-16 * age) }
            return (noise(index) - 0.5) * exp(-21 * age) + 0.27 * sin(tau * 195 * age) * exp(-26 * age)
        }
        let frames = analyzer.process(samples)
        for feature in frames { planner.hear(feature) }
        planner.finish()
        print("Analyzed \(frames.count) frames; \(planner.sequence) contacts, \(planner.skipped) skipped")
        for (index,track) in planner.limbs.enumerated() { print(index,track.map { "\($0.voice):\($0.contact)" }) }
        let anchor = planner.limbs.flatMap { $0 }.first(where: { $0.voice == .snare && $0.contact > 0.25 })?.contact ?? 1.5
        for (index,offset) in [-0.18,-0.09,-0.035,0,0.05,0.13].enumerated() {
            let time = anchor + offset
            var frame = BandFrame(time: time,clock: Float(time),left: planner.window(.left,at: time),
                                  right: planner.window(.right,at: time),pedal: planner.window(.pedal,at: time))
            frame.moment.ready = 1
            frame.moment.snare = frame.left.impulse(time,16)
            frame.moment.kick = frame.pedal.impulse(time,13)
            scene.reset()
            scene.box(Vec(0,-0.101,0),Vec(3.31,0.201,2.44),Ink(0x924733,.wood),0.065)
            scene.box(Vec(0,-0.315,0),Vec(3.55,0.24,2.66),.rubber,0.08)
            scene.drummer(frame)
            let lens = Lens(eye: Vec(-1.48,2.03,4.0),target: Vec(0,0.94,0),fov: 0.658)
            try gpu.render(scene,lens: lens,lighting: frame.lighting,into: target)
            let image = try imageFromTexture(target)
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".work/study-\(index).png"))
        }
    }
}

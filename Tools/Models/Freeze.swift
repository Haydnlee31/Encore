import Foundation
import simd

private struct Prop: Encodable {
    let mesh: String
    let model: [Quad]
    let color: Quad
    let surface: Quad

    init(_ mesh: Mesh, _ item: Instance) {
        self.mesh = String(describing: mesh)
        model = (0..<4).map { item.model[$0] }
        color = item.color
        surface = item.surface
    }
}

private struct Prototype: Encodable {
    let positions: [Quad]
    let normals: [Quad]
    let triangles: [UInt16]
}

private struct Impact: Encodable {
    let voice: DrumVoice
    let time: Double
    let tip: Prop
    let target: Prop
}

private struct Footfall: Encodable {
    let lift: Float
    let sole: Prop
    let wedge: Prop
}

private struct StrokePath: Encodable {
    let sample: Int
    let hand: String
    let grip: Vec
    let tip: Vec
    let impact: String?
}

private struct Slate: Encodable {
    let time: Double
    var rooms: [String:[Prop]] = [:]
    var library: [String:Prototype] = [:]
    var impacts: [Impact] = []
    var footfalls: [Footfall] = []
    var paths: [StrokePath] = []
}

@main private enum Freeze {
    static func main() throws {
        let instant = CommandLine.arguments.dropFirst().compactMap { Double($0) }.first ?? 8.404
        let decoder = try Decoder(url: URL(fileURLWithPath: "Resources/Soundcheck.wav"),tail: 0)
        let show = Show(retention: nil)
        while !decoder.finished { show.append(try decoder.read(),finished: decoder.finished) }
        precondition((0...decoder.duration).contains(instant))
        var slate = Slate(time: instant)
        let frame = show.sample(at: instant)
        let rig = RigPose(frame.moment)
        let set = SetBuilder()
        let meshes = Mesh.allCases.filter { ![Mesh.ticket,.beam,.fleck].contains($0) }
        func section(_ label: String, space: Transform = identity, _ draw: () -> Void) {
            set.reset()
            set.group(space,draw)
            slate.rooms[label] = meshes.flatMap { mesh in set.batches[mesh.rawValue].map { Prop(mesh,$0) } }
        }
        section("01 The garage") {
            set.garage(frame,rig: rig)
            if rig.city > 0.002 { set.rooftop(frame,rig: rig) }
            if rig.arena > 0.002 { set.arena(frame,rig: rig,house: HouseSeats(density: 0),settings: ShowSettings()) }
        }
        section("02 Floor and backline") { set.backline(frame) }
        section("03 Drums",space: StagePlan.drums) { set.drummer(frame) }
        section("04 Bass",space: StagePlan.bass) { set.stringPlayer(frame,bass: true) }
        section("05 Guitar",space: StagePlan.guitar) { set.stringPlayer(frame,bass: false) }
        section("06 Keys",space: StagePlan.keys) { set.vocalist(frame) }
        var archive = try Workshop(URL(fileURLWithPath: "Resources/Workshop.enc"))
        let library = try archive.read()
        for mesh in meshes {
            let geometry = try Geometry(mesh,workshop: library)
            slate.library[String(describing: mesh)] = Prototype(positions: geometry.vertices.map(\.position),
                normals: geometry.vertices.map(\.normal),triangles: geometry.indices)
        }
        for strike in show.planner.limbs.flatMap({ $0 }) {
            set.reset()
            set.drummer(show.sample(at: strike.contact))
            let anchor = Kit.surface(strike.voice)
            let metal = [DrumVoice.hat,.openHat,.crash].contains(strike.voice)
            let head: Mesh = metal ? .cymbal : .barrel
            let surfaces = set.batches[head.rawValue].filter { metal || $0.color == Ink(0xf2d7b3).color }
            let target = surfaces.min { distance(anchor,$0.model.origin) < distance(anchor,$1.model.origin) }!
            precondition(distance(anchor,target.model.origin) < 0.02)
            let width: Float = strike.limb == .pedal ? 0.095 : 0.033
            let tips = set.batches[Mesh.bead.rawValue].filter {
                abs(length($0.model.columns.0)-width) < 0.0001 && $0.color == Ink.bone.color
            }
            precondition(tips.count == (strike.limb == .pedal ? 1 : 2))
            let tip = tips[strike.limb == .right ? 1 : 0]
            slate.impacts.append(Impact(voice: strike.voice,time: strike.contact,tip: Prop(.bead,tip),target: Prop(head,target)))
        }
        for tick in 0...80 {
            var pose = frame
            pose.moment.step = Float(tick)/80
            set.reset()
            set.stringPlayer(pose,bass: false)
            let wedge = set.batches[Mesh.pillow.rawValue].first {
                abs(length($0.model.columns.0) - 0.717) < 0.0001 && $0.color == Ink.rubber.color
            }!
            let foot = set.batches[Mesh.sole.rawValue][1]
            slate.footfalls.append(Footfall(lift: pose.moment.step,sole: Prop(.sole,foot),wedge: Prop(.pillow,wedge)))
        }
        for tick in 0..<Int(decoder.duration * 60) {
            let sample = show.sample(at:Double(tick) / 60)
            set.reset()
            set.drummer(sample,withKit:false)
            let local = set.batches[Mesh.bearHead.rawValue][0].model.inverse
            for hand in [Limb.left,.right] {
                let stick = sample.stick(hand)
                slate.paths.append(StrokePath(sample:tick,hand:String(describing:hand),
                    grip:local.point(stick.grip),tip:local.point(stick.tip),impact:stick.contact?.voice.rawValue))
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(slate).write(to: URL(fileURLWithPath: ".work/stage.json"),options: .atomic)
        print("Exported \(slate.rooms.values.reduce(0) { $0 + $1.count }) props and \(slate.impacts.count) impacts.")
    }
}

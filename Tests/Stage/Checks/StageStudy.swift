import Foundation
import CryptoKit
import simd

private struct Bounds {
    let minimum: Vec
    let maximum: Vec
    let children: [Bounds]

    init(_ mesh: Geometry, subset: ArraySlice<UInt16>? = nil) {
        var lower = Vec(repeating: Float.infinity)
        var upper = -lower
        let indices = subset ?? mesh.indices[...]
        for index in indices {
            let vertex = mesh.vertices[Int(index)]
            let value = Vec(vertex.position.x,vertex.position.y,vertex.position.z)
            lower = min(lower,value)
            upper = max(upper,value)
        }
        minimum = lower
        maximum = upper
        if indices.count > 18 {
            let split = indices.count/6*3
            children = [Bounds(mesh,subset:indices.prefix(split)),Bounds(mesh,subset:indices.dropFirst(split))]
        } else { children = [] }
    }

    func nearest(_ point: Vec, model: Transform) -> Float {
        let local = model.inverse.point(point)
        return nearest(point,local:local,model:model)
    }

    private func nearest(_ point: Vec, local: Vec, model: Transform) -> Float {
        let clamped = min(max(minimum,local),maximum)
        let bound = distance(point,model.point(clamped))
        if bound > 0.16 || children.isEmpty { return bound }
        let left = children[0].nearest(point,local:local,model:model)
        let right = children[1].nearest(point,local:local,model:model)
        return min(left,right)
    }
}

struct StageStudy {
    let soundcheck: TouchStudy
    let kit: AnalysisFixtures
    private let bounds: [Bounds]

    init(soundcheck: TouchStudy,kit: AnalysisFixtures) throws {
        self.soundcheck = soundcheck
        self.kit = kit
        var workshop = try Workshop(URL(fileURLWithPath:"Resources/Workshop.enc"))
        let library = try workshop.read()
        bounds = try Mesh.allCases.map { Bounds(try Geometry($0,workshop: library)) }
    }

    private func ride() -> AnalysisMetrics {
        let options: Experiments = [.standard,.tracking]
        let show = Show(options: options)
        show.append(soundcheck.run.frames,finished:true)
        let theater = Theater()
        let settings = ShowSettings(options: options)
        var nearMiss = 0
        var minimum: Float = .infinity
        var nearest: Mesh = .box
        var closestTime: Double = 0
        var heldFrames = 0
        var tipCrops = 0
        var frameCount = 0
        var starts: [Double] = []
        var take: FlyBy?
        var lastEye: Vec?
        var lastDirection: Vec?
        var peakSpeed: Float = 0
        var peakAngular: Float = 0
        var peakVelocityChange: Float = 0
        var lastVelocity = Vec.zero
        for index in 0..<3660 {
            let time = Double(index)/60
            let frame = show.sample(at: time)
            guard let ride = frame.moment.cut.ride else { take = nil; lastEye = nil; lastDirection = nil; continue }
            if take == nil { starts.append(roundedMetric(ride.start)); take = ride; lastVelocity = .zero }
            frameCount += 1
            theater.compose(frame,settings: settings,aspect: 16/9)
            let lens = theater.lens
            let forward = normalize(lens.target-lens.eye)
            if let lastEye,let lastDirection {
                let velocity = (lens.eye-lastEye)*60
                peakSpeed = max(peakSpeed,length(velocity))
                peakAngular = max(peakAngular,acos(min(1,dot(forward,lastDirection)))*180/Float.pi)
                peakVelocityChange = max(peakVelocityChange,length(velocity-lastVelocity))
                lastVelocity = velocity
            }
            lastEye = lens.eye
            lastDirection = forward
            var clearance: Float = .infinity
            for mesh in Mesh.allCases where ![.ticket,.beam,.fleck].contains(mesh) {
                let boundary = bounds[mesh.rawValue]
                for instance in theater.set.batches[mesh.rawValue] {
                    let gap = boundary.nearest(lens.eye,model: instance.model)
                    clearance = min(clearance,gap)
                    if gap < minimum { minimum = gap; nearest = mesh; closestTime = time }
                }
            }
            if clearance <= 0.074 { nearMiss += 1 }
            if time >= ride.start+ride.duration {
                heldFrames += 1
                for limb in [Limb.left,.right] {
                    let point = StagePlan.drums.point(frame.stick(limb).tip)
                    let clip = lens.matrix(aspect: 16/9) * Quad(point,1)
                    if clip.w <= 0 || abs(clip.x) >= clip.w || abs(clip.y) >= clip.w { tipCrops += 1 }
                }
            }
        }
        print("Dolly",starts,frameCount,"frames. Closest box",nearest,minimum,closestTime,"clips",nearMiss,"angular",peakAngular,"speed",peakSpeed,"step",peakVelocityChange,"tips out",tipCrops)
        precondition(starts.count == 2 && nearMiss == 0 && heldFrames > 0 && tipCrops == 0)
        var interrupted = 0
        var maxStep: Float = 0
        let wide = StageCamera.locked(.house)
        for tempo: Double in [80,90,120,150,180] {
            for cut: Double in [0.05,0.24,0.48,0.67,0.87,1.2] {
                for outcome in [Chapter.peak,.breakdown,.idle] {
                    var route = FlyBy(time: 0,bpm:tempo)
                    var previous = route.lens(at:0,home:wide)
                    var cue = Moment()
                    for index in 1...720 {
                        let time = Double(index)/60
                        cue.feature.time = time
                        cue.chapter = time >= cut * route.duration ? outcome : .rising
                        route.observe(cue)
                        let camera = route.lens(at:time,home:wide)
                        precondition(length(camera.target-camera.eye)>0.15)
                        maxStep = max(maxStep,distance(camera.eye,previous.eye))
                        previous = camera
                        if route.finished(at: time) { break }
                    }
                    precondition(distance(previous.eye,wide.eye) < 0.001 && abs(previous.fov-wide.fov) < 0.001)
                    interrupted += 1
                }
            }
        }
        return ["starts":starts,"frames":frameCount,"closestBox":String(describing:nearest),"closestSecond":roundedMetric(closestTime),
                "minClearanceMM":roundedMetric(Double(minimum)*1000),"within74mm":nearMiss,"postTravelTipChecks":heldFrames*2,
                "croppedTips":tipCrops,"maxSpeed":roundedMetric(Double(peakSpeed)),"maxAngularDegreesPerFrame":roundedMetric(Double(peakAngular)),
                "maxDeltaSpeed":roundedMetric(Double(peakVelocityChange)),"interruptionsReturned":interrupted,"maxInterruptedStep":roundedMetric(Double(maxStep))]
    }

    private func crowd() -> AnalysisMetrics {
        var report: AnalysisMetrics = [:]
        for density in [0,1,2] {
            let house = HouseSeats(density:density)
            let seats = house.seats
            let outside = seats.filter { ticket in
                let point = ticket.model.origin
                return abs(point.x) < 6.28 && (-3.452...2.431).contains(point.z)
            }
            let participants = seats.filter { $0.surface.z >= 0.149 }
            let delays = participants.map { Double($0.surface.y) }
            let phases = Set(participants.map { Int($0.surface.z * 32) })
            let rail = participants.filter { $0.surface.w > 0 }.map { Double($0.surface.y)*1000 }
            let top = participants.filter { $0.model.origin.y > 7.5 }.map { Double($0.surface.y)*1000 }
            report["density\(density)"] = ["total":seats.count,"rear":house.rearCount,"participation":fraction(participants.count,seats.count),
                "frontRailDelayMs":errorSummary(rail),"upperRowsDelayMs":errorSummary(top),
                "occupiedPhaseBinsOf32":phases.count,"insideDeckProxy":outside.count,"waveDelayMs":errorSummary(delays.map { $0*1000 })] as AnalysisMetrics
            precondition(outside.isEmpty)
            print("Seats",density,seats.count,"on deck",outside.count)
        }
        return report
    }

    private func hash(_ frame: BandFrame, theater: Theater) -> String {
        theater.compose(frame,settings:ShowSettings(),aspect:16/9)
        var fingerprint = SHA256()
        for batch in theater.set.batches {
            batch.withUnsafeBytes { fingerprint.update(bufferPointer:$0) }
        }
        let lights = frame.lighting
        let state = [lights.timbre,lights.rhythm,lights.concert,
                     Quad(lights.time,lights.arena,lights.stars,lights.beat),Quad(lights.build,lights.pulse,lights.motif,frame.moment.ready)]
        state.withUnsafeBytes { fingerprint.update(bufferPointer:$0) }
        return fingerprint.finalize().map { String(format:"%02x",$0) }.joined()
    }

    private func repeatability() -> AnalysisMetrics {
        let master = Show()
        master.append(soundcheck.run.frames,finished:true)
        let theater = Theater()
        let times: [Double] = [0.7,1.45,7.4,8.9,16.5,20.95,21.4,25.5,32.5,33.4,33.7,34.1,34.9,40.4,46.4,51.4,59.8]
        let reference = times.map { hash(master.sample(at:$0),theater:theater) }
        var comparisons = 0
        for fps: Double in [24,30,60,90,120] {
            let streamed = Show()
            var previous = 0
            var position = 0.0
            for (index,stop) in times.enumerated() {
                while position < stop {
                    let end = soundcheck.run.frames.firstIndexAfter(position + 2.4,by:\.time)
                    streamed.append(Array(soundcheck.run.frames[previous..<end]),finished:end == soundcheck.run.frames.count)
                    _ = streamed.sample(at:position)
                    previous = end
                    position += 1/fps
                }
                let live = streamed.sample(at:stop)
                precondition(hash(live,theater:theater) == reference[index])
                comparisons += 1
            }
            for (index,stop) in times.enumerated().reversed() {
                precondition(hash(streamed.sample(at:stop),theater:theater) == reference[index])
                comparisons += 1
            }
        }
        let replay = Reprise(moments:master.moments,end:51)!
        var different = 0
        var samePoses = 0
        for (index,time) in times.enumerated() where (replay.start..<replay.end).contains(time) {
            var frame = master.sample(at:time)
            let before = frame.moment.cut.shot
            frame.moment.cut = replay.camera(at:time)
            if frame.moment.cut.shot != before { different += 1 }
            precondition(hash(frame,theater:theater) == reference[index])
            samePoses += 1
        }
        precondition(different >= 3 && Reprise(moments:master.moments,end:1) == nil)
        return ["matchingHashes":comparisons,"checkpoints":times,"sha256":reference,
                "repriseStart":roundedMetric(replay.start),"repriseEnd":replay.end,"samePoseAndLight":samePoses,"changedShots":different]
    }

    func measurements() throws -> AnalysisMetrics {
        ["seed":kit.seed,"camera":ride(),"audience":crowd(),"replay":repeatability(),"choices":try SceneChoices(seed:kit.seed).measure()]
    }
}

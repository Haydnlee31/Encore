import Foundation

final class Show {
    private(set) var director = Direction()
    private(set) var planner: StickPlanner
    private(set) var moments: [Moment] = []
    private var nextTrim = 81.0
    let options: Experiments
    let live: Bool
    let retention: Double?

    init(live: Bool = false, options: Experiments = .standard, retention: Double? = 76) {
        self.live = live
        self.options = options
        self.retention = retention
        planner = StickPlanner(live: live,advanced: options.contains(.limbs))
        nextTrim = (retention ?? 76) + 3
    }

    var duration: Double { moments.last?.time ?? 0 }

    func append(_ features: [AudioFeatures], finished: Bool = false) {
        for feature in features {
            planner.hear(feature)
            moments.append(director.update(feature,options: options))
        }
        if finished { planner.finish() }
        if let retention, duration > nextTrim {
            let cutoff = duration - retention
            let count = moments.firstIndexAfter(cutoff,by: \.time)
            moments.removeFirst(count)
            planner.trim(before: cutoff - 2)
            nextTrim += 3
        }
    }

    func sample(at time: Double, clock: Float? = nil) -> BandFrame {
        let index = moments.firstIndexAfter(time,by: \.time)
        let moment = index > 0 ? moments[index-1] : Moment()
        var frame = BandFrame(moment: moment,time: time,clock: clock ?? Float(time),
                              left: planner.window(.left,at: time),right: planner.window(.right,at: time),
                              pedal: planner.window(.pedal,at: time))
        for limb in [Limb.left,.right] {
            let track = planner.limbs[limb.rawValue]
            let end = track.firstIndexAfter(time,by: \.contact)
            for stroke in track.prefix(end).reversed() {
                if time - stroke.contact > 1.65 { break }
                if stroke.voice == .crash && stroke.contact > (frame.crash?.contact ?? -1) { frame.crash = stroke }
                if (stroke.voice == .hat || stroke.voice == .openHat) && stroke.contact > (frame.hat?.contact ?? -1) { frame.hat = stroke }
            }
            for stroke in track.dropFirst(end) {
                if stroke.contact - time > 0.16 { break }
                if stroke.voice == .crash && stroke.contact < (frame.nextCrash?.contact ?? .infinity) { frame.nextCrash = stroke }
                if (stroke.voice == .hat || stroke.voice == .openHat) && stroke.contact < (frame.nextHat?.contact ?? .infinity) { frame.nextHat = stroke }
            }
        }
        return frame
    }
}

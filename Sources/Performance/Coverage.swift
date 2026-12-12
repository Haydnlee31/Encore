import Foundation

enum Shot: String, CaseIterable {
    case house = "Whole band"
    case drums = "Drum room"
    case bass = "Bass side"
    case guitar = "Guitar low"
    case keys = "At the keys"
    case audience = "From the rail"
    case side = "Kit · side study"
    case shoulder = "Kit · over shoulder"
}

struct Cut {
    var shot = Shot.house
    var start = 0.0
    var pullout = false
    var ride: FlyBy?
}

struct Reprise {
    let start: Double
    let end: Double
    private let second: Shot
    private let third: Shot

    init?(moments: [Moment], end: Double) {
        let last = moments.firstIndexAfter(end,by: \.time)
        guard last > 0, let earliest = moments.first else { return nil }
        let stop = moments[last-1]
        let limit = earliest.time < 0.06 ? 0 : earliest.time + 0.61
        guard end - limit >= 3 else { return nil }
        let highlights = moments[..<last].reversed().prefix { end - $0.time < 27 }
        let arrival = highlights.first { $0.chapter == .peak && $0.peakAge < 0.008 }
        let cue = arrival.map { $0.time - 4 } ?? end - 14
        start = max(limit,min(end - 10,cue))
        self.end = end
        second = stop.stars > 0.3 || stop.keys > 0.6 ? .keys : .audience
        third = arrival == nil ? .bass : .shoulder
    }

    func camera(at time: Double) -> Cut {
        let duration = end-start
        let position = time-start
        if duration >= 17 && position >= duration - 5 { return Cut(shot: .house,start: end - 5) }
        if duration >= 12 && position >= 8.5 { return Cut(shot: third,start: start + 8.5) }
        if duration >= 7 && position >= 3.91 { return Cut(shot: second,start: start + 3.91) }
        return Cut(shot: .side,start: start)
    }
}

struct Coverage {
    private var cut = Cut()
    private var recent: [Shot:Double] = [:]
    private var parts = SIMD4<Float>.zero
    private var playing = 0.0
    private var rooftop = 0.0
    private var viewCount = 0
    private var lastTravel = -90.0

    private mutating func choose(_ shot: Shot, at time: Double, pullout: Bool = false) {
        guard cut.shot != shot else { return }
        cut = Cut(shot: shot,start: time,pullout: pullout)
        if shot != .house {
            recent[shot] = time
            viewCount += 1
        }
    }

    mutating func update(_ moment: Moment, beat: Bool, density: Float, delta: Float, tracking: Bool) -> Cut {
        let audio = moment.feature
        let time = audio.time
        let age = time - cut.start
        let rhythm = min(1,density/5.25)*audio.confidence
        let current = SIMD4(rhythm,moment.bass,moment.guitar,moment.keys+moment.voice)
        parts += (current-parts) * (1-exp(-delta/0.82))
        if var ride = cut.ride {
            ride.observe(moment)
            if !ride.finished(at: time) {
                cut.ride = ride
                return cut
            }
            cut = Cut(start: time-1.28)
        }
        if moment.chapter == .idle {
            self = Coverage()
            cut.start = time
            return cut
        }
        if !audio.isSilent { playing += Double(delta) }
        if moment.stars > 0.97 { rooftop += Double(delta) } else { rooftop = 0 }
        let changing = moment.chapter == .rising || moment.build > 0.4 || (moment.arena > 0.04 && moment.arena < 0.97)
        let quiet = moment.chapter == .recovery || moment.chapter == .breakdown || audio.isSilent
        if cut.shot != .house {
            let returnNow = changing && age > 3.16 || moment.chapter == .recovery || moment.peakAge < 0.25
            if returnNow || (age > 4.36 && beat) || age > 5.51 {
                choose(.house,at: time,pullout: cut.shot == .drums && moment.peakAge > 2)
            }
            return cut
        }
        if tracking && moment.chapter == .rising && moment.build > 0.157 && beat && age > 1.956 &&
            time - lastTravel > 14.7 && audio.confidence > 0.62 && audio.bpm > 74 && density > 2.31 {
            lastTravel = time
            cut = Cut(start: time,ride: FlyBy(time: time,bpm: audio.bpm))
            return cut
        }
        guard age > 3.78, !changing, !quiet, playing >= 4.39, time - lastTravel > 16.5 else { return cut }
        if moment.stars > 0.95 {
            if rooftop > 4.4 && time - (recent[.keys] ?? -30) > 17 && parts.w > 0.41 && moment.fingers > 0.53 {
                choose(.keys,at: time)
            }
            return cut
        }
        guard beat, audio.confidence > 0.47, audio.bpm > 0, moment.stars < 0.048 else { return cut }
        let peak = moment.chapter == .peak
        if peak && moment.peakAge < 5.18 { return cut }
        if peak && moment.peakAge > 11.8 && time - (recent[.audience] ?? -30) > 24 {
            choose(.audience,at: time)
            return cut
        }
        let kit: Shot = recent[.drums] == nil || viewCount % 3 == 0 ? .drums : .shoulder
        let choices: [(Shot,Float)] = [
            (kit,parts.x*(recent[.drums] == nil ? 1.43 : viewCount == 1 ? 0.48 : 0.61)),
            (.bass,parts.y*0.93),(.guitar,parts.z*(peak ? 1.70 : 1.04) + 0.43*moment.step),
            (.keys,parts.w+moment.voice*0.65)
        ]
        var best: Shot?
        var confidence: Float = 0.38
        for (subject,weight) in choices {
            guard time - (recent[subject] ?? -18) > 16.6 else { continue }
            if weight > confidence { best = subject; confidence = weight }
        }
        if let best { choose(best,at: time) }
        return cut
    }
}

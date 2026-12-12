import AVFoundation
import QuartzCore

struct ListeningStats {
    var queueDepth = 0
    var drops = 0
    var analysisMS: Double = 0
    var captureMS: Double = 0
    var history: Double = 0
    var analyzed: Double = 0
    var discontinuities = 0
    var packets = 0
    var lastSignal: Double?
    var recent: [DrumHit] = []
    var error: String?
}

struct SourceIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

final class Decoder {
    let file: AVAudioFile
    let sampleRate: Double
    let duration: Double
    let analyzer: MusicAnalyzer
    private let buffer: AVAudioPCMBuffer
    private var remainingTail: Int
    private(set) var finished = false

    init(url: URL, tail: Double = 5) throws {
        file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        sampleRate = format.sampleRate
        guard file.length > 0, (4000...384000).contains(sampleRate), (1...32).contains(format.channelCount),
              let storage = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
            throw SourceIssue("Choose a readable, non-empty audio file.")
        }
        buffer = storage
        duration = Double(file.length) / sampleRate
        remainingTail = Int(tail * sampleRate)
        analyzer = MusicAnalyzer(sampleRate: sampleRate)
    }

    func read() throws -> [AudioFeatures] {
        guard !finished else { return [] }
        if file.framePosition >= file.length {
            let count = min(4096,remainingTail)
            remainingTail -= count
            finished = remainingTail <= 0
            return analyzer.process([Float](repeating: 0,count: count))
        }
        try file.read(into: buffer, frameCount: AVAudioFrameCount(min(Int64(buffer.frameCapacity),file.length - file.framePosition)))
        let frames = Int(buffer.frameLength)
        guard frames > 0, let channels = buffer.floatChannelData else { throw SourceIssue("Audio decoding stopped early.") }
        let count = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0,count: frames)
        for channel in 0..<count {
            let samples = channels[channel]
            for index in 0..<frames { mono[index] += samples[index] }
        }
        let gain = 1 / Float(count)
        for index in 0..<frames { mono[index] *= gain }
        return analyzer.process(mono)
    }
}

final class ListeningSession: @unchecked Sendable {
    private let lock = NSLock()
    private let job = DispatchQueue(label: "ENCORE.decode",qos: .userInitiated)
    private let options: Experiments
    private let decoder: Decoder?
    private var analyzer: MusicAnalyzer?
    private var rate = 0.0
    private var lastEnd: Double?
    private var receivedFrames: Int64 = 0
    private var origin = 0.0
    private var show: Show
    private var stats = ListeningStats()
    private var active = false
    private var stopped = false
    private var readThrough = 0.0
    private var complete = false
    var duration: Double { decoder?.duration ?? 0 }

    init(decoder: Decoder? = nil, options: Experiments) {
        self.decoder = decoder
        self.options = options
        show = Show(live: decoder == nil,options: options,retention: decoder == nil ? 3 : 76)
    }

    func stop() { lock.withLock { stopped = true } }

    func request(through time: Double) {
        guard let decoder else { return }
        let launch = lock.withLock {
            readThrough = max(time,readThrough)
            guard !active, !stopped, !complete, stats.error == nil, stats.analyzed < time else { return false }
            active = true
            return true
        }
        if launch {
            job.async { [weak self] in
                guard let self else { return }
                do {
                    while self.needsMore() {
                        let start = CACurrentMediaTime()
                        let features = try decoder.read()
                        self.publish(features, started: start, finished: decoder.finished)
                    }
                } catch {
                    self.lock.withLock { self.active = false; self.stats.error = error.localizedDescription }
                }
            }
        }
    }

    private func needsMore() -> Bool {
        lock.withLock {
            if stopped || complete || stats.analyzed >= readThrough {
                active = false
                return false
            }
            return true
        }
    }

    func receive(_ packet: TapPacket) {
        let start = CACurrentMediaTime()
        guard !lock.withLock({ stopped }) else { return }
        let discontinuity = rate != packet.sampleRate || abs(packet.hostTime - (lastEnd ?? packet.hostTime)) > 0.066
        if discontinuity || analyzer == nil {
            analyzer = MusicAnalyzer(sampleRate: packet.sampleRate)
            rate = packet.sampleRate
            receivedFrames = 0
            lock.withLock {
                if lastEnd != nil { stats.discontinuities += 1 }
                show = Show(live: true,options: options,retention: 3)
                stats.recent.removeAll()
                stats.lastSignal = nil
                origin = packet.hostTime
            }
        }
        receivedFrames += Int64(packet.samples.count)
        lastEnd = packet.hostTime + Double(packet.samples.count) / packet.sampleRate
        guard let analyzer else { return }
        let features = analyzer.process(packet.samples)
        publish(features,started: start,packet: packet)
    }

    private func publish(_ features: [AudioFeatures],started: Double,packet: TapPacket? = nil,finished: Bool = false) {
        lock.withLock {
            guard !stopped else { return }
            show.append(features,finished: finished)
            complete = finished
            stats.analyzed = show.duration
            stats.history = show.moments.first?.time ?? 0
            if let packet {
                stats.packets += 1
                stats.queueDepth = packet.queueDepth
                stats.drops = packet.drops
                stats.captureMS = (started - packet.hostTime) * 1000
                if let lastEnd {
                    let drift = lastEnd - Double(receivedFrames) / rate - origin
                    origin += abs(drift) > 0.006 ? drift : drift * 0.012
                }
            }
            if features.contains(where: { !$0.isSilent }) { stats.lastSignal = CACurrentMediaTime() }
            stats.analysisMS = (CACurrentMediaTime() - started) * 1000
        }
    }

    func snapshot() -> ListeningStats { lock.withLock { stats } }

    func reprise(endingAt end: Double) -> Reprise? {
        guard decoder != nil else { return nil }
        return lock.withLock { Reprise(moments: show.moments,end: end) }
    }

    func sample(position: Double?, host: Double, offset: Double, clock: Float) -> (BandFrame, ListeningStats) {
        lock.withLock {
            let time = position ?? (origin > 0 ? host - origin : 0)
            let requested = max(0,time + offset)
            var frame = show.sample(at: requested,clock: clock)
            let end = show.moments.firstIndexAfter(requested,by: \.time)
            var events: [DrumHit] = []
            for moment in show.moments.prefix(end).reversed() {
                if requested - moment.time > 0.86 || events.count >= 6 { break }
                events.append(contentsOf: moment.feature.hits)
            }
            var diagnostic = stats
            diagnostic.recent = events
            if position == nil, requested - stats.analyzed > 0.35 {
                let fade = 1 - ramp(0.35,1.55,Float(requested - stats.analyzed))
                frame.moment.ready *= fade
                frame.moment.force *= fade
                frame.moment.arena *= fade
                frame.moment.beat = 0
                frame.moment.kick = 0
                frame.moment.snare = 0
                if fade == 0 { frame = BandFrame(clock: clock) }
            }
            return (frame, diagnostic)
        }
    }
}

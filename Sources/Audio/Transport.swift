import AVFoundation
import QuartzCore

final class FileDeck {
    let file: AVAudioFile
    let duration: Double
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var startSample: AVAudioFramePosition = 0
    private var scheduled = false
    private var cache: Double = 0
    private var lastHost = 0.0
    private var outputDelay = 0.0
    private var playing = false
    private var routeObserver: NSObjectProtocol?
    var onRouteChange: (() -> Void)?
    var volume: Float {
        get { player.volume }
        set { player.volume = min(1,max(0,newValue)) }
    }

    init(url: URL) throws {
        file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard file.length > 0, format.sampleRate > 0, format.channelCount > 0, format.channelCount <= 8 else {
            throw SourceIssue("Choose an unprotected mono or stereo audio file.")
        }
        duration = Double(file.length) / format.sampleRate
        engine.attach(player)
        engine.connect(player,to: engine.mainMixerNode,format: format)
        routeObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,object: engine,queue: .main) { [weak self] _ in
            self?.onRouteChange?()
        }
    }

    deinit {
        if let routeObserver { NotificationCenter.default.removeObserver(routeObserver) }
        player.stop()
        engine.stop()
    }

    private func schedule() {
        let remaining = max(0,file.length - startSample)
        guard remaining > 0 else { return }
        var position = startSample
        while position < file.length {
            let count = AVAudioFrameCount(min(Int64(UInt32.max),file.length - position))
            player.scheduleSegment(file,startingFrame: position,frameCount: count,at: nil,completionHandler: nil)
            position += Int64(count)
        }
        scheduled = true
    }

    func play() throws {
        if !engine.isRunning {
            guard engine.outputNode.outputFormat(forBus: 0).channelCount > 0 else { throw SourceIssue("Select an available sound output and retry.") }
            engine.prepare()
            try engine.start()
        }
        if !scheduled { schedule() }
        guard scheduled else { return }
        outputDelay = engine.outputNode.presentationLatency
        lastHost = CACurrentMediaTime()
        player.play()
        playing = true
    }

    func pause() {
        cache = position()
        playing = false
        player.pause()
    }

    func seek(to time: Double, resume: Bool) throws {
        player.stop()
        scheduled = false
        playing = false
        cache = min(duration,max(0,time))
        startSample = AVAudioFramePosition((cache * file.processingFormat.sampleRate).rounded())
        if resume { try play() }
    }

    func position(host: Double = CACurrentMediaTime()) -> Double {
        guard playing else { return cache }
        let rate = file.processingFormat.sampleRate
        if let rendered = player.lastRenderTime, rendered.isHostTimeValid,
           let elapsed = player.playerTime(forNodeTime: rendered), elapsed.isSampleTimeValid {
            let stamp = AVAudioTime.seconds(forHostTime: rendered.hostTime)
            let sample = Double(startSample) / rate + Double(elapsed.sampleTime) / elapsed.sampleRate
            let age = min(0.060,max(-0.060,host - stamp))
            cache = max(cache,sample + age - outputDelay)
            lastHost = host
        } else if cache > duration - 0.25 {
            cache += max(0,host - lastHost)
            lastHost = host
        }
        return min(duration,cache)
    }

    var latencyMS: Double { outputDelay * 1000 }
}

final class Transport {
    enum State: Equatable { case stopped, loading, playing, paused, listening, ending, failed }
    private(set) var state = State.stopped {
        didSet { updatePlaybackTimer() }
    }
    private var playbackTimer: Timer?
    private var lastAdvance = 0.0
    private(set) var title = "The Green Room"
    private(set) var message = ""
    private(set) var stats = ListeningStats()
    private(set) var position: Double = 0
    private var reprise: Reprise?
    var replayEnd: Double? { reprise?.end }
    private(set) var lastFile: URL?
    private(set) var currentSource: TapSource?
    private var session: ListeningSession?
    private var deck: FileDeck?
    private var tap: AudioTap?
    private var lineCheck: LineCheck?
    private var endTime: Double = 0
    private var generation = 0
    private var started = CACurrentMediaTime()
    private var lastFrame = BandFrame()
    private var stoppedMoment = Moment()
    private var stopTime = -99.0
    private var clockBase: Float = 0
    private var idleEpoch = CACurrentMediaTime()
    var options = Experiments.standard
    var offset = 0.0
    var volume: Float = 0.68 { didSet { deck?.volume = volume } }
    var onChange: (() -> Void)?
    var duration: Double { deck?.duration ?? 0 }
    var latencyMS: Double { deck?.latencyMS ?? 0 }
    var isActive: Bool { state == .listening || state == .playing || state == .loading }
    var canReplay: Bool { deck != nil && reprise == nil && min(duration,position) > 3 && options.contains(.replay) && (state == .playing || state == .paused || state == .ending) }
    var status: String {
        switch state {
        case .stopped: return "Ready"
        case .loading: return "Tuning up…"
        case .paused: return "Paused"
        case .ending: return "Last notes"
        case .failed: return "Source stopped"
        case .playing: return replayEnd == nil ? "Playing" : "Instant replay"
        case .listening:
            if stats.packets == 0 { return "Connecting…" }
            if stats.lastSignal == nil && CACurrentMediaTime() - started > 5 { return "Quiet · check access" }
            return lastFrame.moment.feature.isSilent ? "Listening · quiet" : "Listening"
        }
    }

    deinit { playbackTimer?.invalidate() }

    private func updatePlaybackTimer() {
        guard state == .loading || state == .playing || state == .ending || lineCheck != nil else {
            playbackTimer?.invalidate()
            playbackTimer = nil
            return
        }
        guard playbackTimer == nil else { return }
        let timer = Timer(timeInterval:0.2,repeats:true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            if now - self.lastAdvance > 0.12 { _ = self.frame(at:now) }
        }
        timer.tolerance = 0.045
        playbackTimer = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    func stop() {
        generation += 1
        session?.stop()
        session = nil
        deck = nil
        tap?.stop()
        tap = nil
        lineCheck?.stop()
        lineCheck = nil
        currentSource = nil
        state = .stopped
        stats = ListeningStats()
        stoppedMoment = lastFrame.moment
        stopTime = CACurrentMediaTime()
        idleEpoch = stopTime - Double(lastFrame.clock)
        position = 0
        reprise = nil
        message = ""
        title = "The Green Room"
        onChange?()
    }

    func fail(_ reason: String) {
        stop()
        state = .failed
        message = reason
        onChange?()
    }

    func play(_ url: URL, title name: String? = nil) {
        stop()
        title = name ?? url.deletingPathExtension().lastPathComponent
        state = .loading
        let ticket = generation
        let experiments = options
        onChange?()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let opened = Result { try Decoder(url: url) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket else { return }
                do {
                    let reader = try opened.get()
                    let deck = try FileDeck(url: url)
                    self.lastFile = url
                    deck.volume = self.volume
                    deck.onRouteChange = { [weak self] in self?.reconnectOutput() }
                    self.deck = deck
                    let session = ListeningSession(decoder: reader,options: experiments)
                    self.session = session
                    session.request(through: 3.5)
                } catch {
                    self.fail("Couldn’t open this audio. Choose a local, unprotected file. \(error.localizedDescription)")
                }
            }
        }
    }

    func listen(_ source: TapSource) {
        stop()
        attach(source)
    }

    func startLineCheck() {
        stop()
        do {
            lineCheck = try LineCheck()
            title = "Finding the soundcheck player…"
            state = .loading
            onChange?()
        } catch { fail("Couldn’t start the macOS soundcheck player. \(error.localizedDescription)") }
    }

    private func finishLineCheck(_ check: LineCheck) {
        let result = check.report
        stop()
        message = result
        onChange?()
    }

    private func attach(_ source: TapSource) {
        title = source.title
        lastFile = nil
        currentSource = source
        let tap = AudioTap()
        let session = ListeningSession(options: options)
        let ticket = generation
        self.tap = tap
        self.session = session
        started = CACurrentMediaTime()
        state = .listening
        onChange?()
        do {
            try tap.start(source: source,receive: { packet in session.receive(packet) },failure: { [weak self] reason in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == ticket else { return }
                    if let check = self.lineCheck, check.finished { self.finishLineCheck(check) }
                    else { self.fail(reason) }
                }
            })
        } catch { fail(error.localizedDescription) }
    }

    private func reconnectOutput() {
        guard state == .playing || state == .paused else { return }
        do { try deck?.seek(to: position,resume: state == .playing) }
        catch { fail("Sound output changed. Select an output, then retry. \(error.localizedDescription)") }
    }

    func toggle() {
        do {
            switch state {
            case .playing: deck?.pause(); state = .paused
            case .paused: try deck?.play(); state = .playing
            case .listening,.loading: stop(); return
            case .stopped,.failed,.ending:
                if let lastFile { play(lastFile) }
                return
            }
            onChange?()
        } catch { fail(error.localizedDescription) }
    }

    func replay() {
        guard canReplay, let deck, let plan = session?.reprise(endingAt:min(duration,position)) else { return }
        do {
            try deck.seek(to: plan.start,resume: true)
            reprise = plan
            position = plan.start
            state = .playing
            onChange?()
        } catch { fail(error.localizedDescription) }
    }

    func frame(at now: Double, displayDelay: Double = 0) -> BandFrame {
        lastAdvance = now
        let clock = Float(now - idleEpoch)
        if let lineCheck {
            if lineCheck.finished { finishLineCheck(lineCheck) }
            else if state == .loading {
                do { if let source = try lineCheck.source(at:now) { attach(source) } }
                catch { fail(error.localizedDescription) }
            }
        }
        guard let session else {
            let age = Float(now - stopTime)
            let fade = 1 - ramp(0.02,1.21,age)
            var frame = BandFrame(clock: clock)
            if fade > 0 {
                frame.moment.ready = stoppedMoment.ready * fade
                frame.moment.handsFree = stoppedMoment.handsFree * fade
                frame.moment.step = stoppedMoment.step * (1 - ramp(0,0.56,age))
                frame.moment.fingers = stoppedMoment.fingers * fade
                frame.moment.fret = blend(5,stoppedMoment.fret,fade)
                frame.moment.string = blend(1,stoppedMoment.string,fade)
                frame.moment.harmony = stoppedMoment.harmony * fade
                frame.moment.arena = stoppedMoment.arena * fade
                frame.moment.stars = stoppedMoment.stars * fade
                frame.moment.light = stoppedMoment.light * fade
                frame.moment.breath = fade
            }
            lastFrame = frame
            return frame
        }
        stats = session.snapshot()
        if let error = stats.error { fail(error); return BandFrame(clock: clock) }
        if state == .loading {
            guard stats.analyzed >= min(0.75,duration), let deck else { return BandFrame(clock: clock) }
            do { try deck.play() } catch { fail(error.localizedDescription); return BandFrame(clock: clock) }
            started = now
            clockBase = clock
            state = .playing
            onChange?()
        }
        if state == .paused { return lastFrame }
        if state == .playing, let deck {
            position = deck.position(host: now)
            if let replayEnd, position >= replayEnd - 0.001 { reprise = nil; onChange?() }
            if position >= duration - 0.001 {
                state = .ending
                endTime = now
                onChange?()
            }
        } else if state == .ending {
            position = duration + now - endTime
            if now - endTime > 4.65 { stop(); return BandFrame(clock: clock) }
        }
        if deck != nil, stats.analyzed - position < 2.4 { session.request(through: position + 4) }
        let ahead = deck == nil ? 0 : displayDelay
        let sceneClock = deck == nil ? clock : clockBase + Float(position + ahead + offset)
        let sample = session.sample(position: deck == nil ? nil : position,host: now,offset: offset + ahead,clock: sceneClock)
        stats = sample.1
        lastFrame = sample.0
        lineCheck?.observe(stats,lastFrame.moment.feature)
        if let reprise { lastFrame.moment.cut = reprise.camera(at:position) }
        return lastFrame
    }
}

import CoreAudio
import Foundation

protocol TapDriver: AnyObject {
    func open(_ source: TapSource, ring: OpaquePointer) throws -> Double
    func checkConnection() throws
    func detach() -> Bool
}

final class AudioTap {
    private let driver: TapDriver
    private let worker = DispatchQueue(label: "ENCORE.capture", qos: .userInitiated)
    private var feed: TapFeed?
    private var consumer: DispatchSourceTimer?
    private var monitor: DispatchSourceTimer?

    static func sources() -> [TapSource] {
        TapCatalog.sources()
    }

    init() {
        driver = CoreAudioTapDriver()
    }

    init(driver: TapDriver) {
        self.driver = driver
    }

    func start(source: TapSource, receive: @escaping (TapPacket) -> Void,
               failure: @escaping (String) -> Void) throws {
        dispatchPrecondition(condition: .onQueue(.main))
        stop()
        let feed = try TapFeed()
        self.feed = feed
        let rate: Double
        do {
            rate = try driver.open(source, ring: feed.ring)
        } catch {
            stop()
            throw error
        }

        let consumer = DispatchSource.makeTimerSource(queue: worker)
        consumer.schedule(deadline: .now(), repeating: .milliseconds(4), leeway: .milliseconds(1))
        consumer.setEventHandler {
            feed.drain(rate: rate, receive: receive)
        }
        self.consumer = consumer
        consumer.activate()

        var watchdog = TapWatchdog(now: ProcessInfo.processInfo.systemUptime)
        let monitor = DispatchSource.makeTimerSource(queue: .main)
        monitor.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(500),
                         leeway: .milliseconds(50))
        monitor.setEventHandler { [weak self, weak feed] in
            guard let self, let feed, self.feed === feed else { return }
            do {
                try self.driver.checkConnection()
                try watchdog.check(published: encoreRingPublished(feed.ring),
                                   drops: encoreRingDrops(feed.ring),
                                   now: ProcessInfo.processInfo.systemUptime)
            } catch {
                self.stop()
                failure(error.localizedDescription)
            }
        }
        self.monitor = monitor
        monitor.activate()
    }

    func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard feed != nil else { return }
        detach()
        worker.sync {}
    }

    private func detach() {
        guard let feed else { return }
        self.feed = nil
        monitor?.cancel()
        monitor = nil
        consumer?.cancel()
        consumer = nil
        encoreRingClose(feed.ring)
        feed.safeToFree = driver.detach()
    }

    deinit {
        detach()
    }
}

private final class TapFeed {
    let ring: OpaquePointer
    var safeToFree = true

    init() throws {
        guard let ring = encoreRingCreate() else {
            throw TapFailure("Not enough memory to listen. Close other apps and retry.")
        }
        self.ring = ring
    }

    func drain(rate: Double, receive: (TapPacket) -> Void) {
        var info = EncoreBufferInfo()
        for _ in 0..<Int(EncoreRingSlots) {
            guard let start = encoreRingPeek(ring, &info) else { break }
            let samples = Array(UnsafeBufferPointer(start: start, count: Int(info.frames)))
            encoreRingPop(ring)
            receive(TapPacket(samples: samples, sampleRate: rate,
                              hostTime: Double(AudioConvertHostTimeToNanos(info.hostTime)) * 1e-9,
                              drops: Int(clamping: info.drops), queueDepth: Int(info.queueDepth)))
        }
    }

    deinit {
        if safeToFree { encoreRingDestroy(ring) }
    }
}

struct TapWatchdog {
    private var lastProgress: Double
    private var published: UInt64 = 0
    private var drops: UInt64 = 0

    init(now: Double) {
        lastProgress = now
    }

    mutating func check(published: UInt64, drops: UInt64, now: Double) throws {
        if self.published != published {
            lastProgress = now
            self.published = published
            self.drops = drops
        } else if now - lastProgress >= 4 {
            if drops != self.drops {
                throw TapFailure("Audio buffers are unusable or backing up. Try a different output and restart listening.")
            }
            throw TapFailure("No audio buffers arrived. Start playback, check System Audio Recording access, then retry.")
        }
    }
}

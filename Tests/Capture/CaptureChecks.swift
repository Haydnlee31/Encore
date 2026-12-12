import CoreAudio
import Foundation
import QuartzCore

private func expectFailure(_ text: String, _ action: () throws -> Void) {
    do {
        try action()
        preconditionFailure("Expected an error containing \(text)")
    } catch {
        precondition(error.localizedDescription.contains(text), "Unexpected error: \(error)")
    }
}

private final class SyntheticDriver: TapDriver {
    var startupError: OSStatus = noErr
    var connectionError: TapFailure?
    var onDetach: (() -> Void)?
    var buffers = 0
    var sampleRate = 48_000.0
    private(set) var firstTick: UInt64 = 0
    private(set) var attached = false
    private(set) var opens = 0
    private(set) var closes = 0

    func open(_ source: TapSource, ring: OpaquePointer) throws -> Double {
        precondition(Thread.isMainThread && !attached)
        opens += 1
        attached = true
        try TapFailure.check(startupError, "start synthetic input")
        firstTick = mach_absolute_time()
        for index in 0..<buffers {
            var sample = Float(index) / 16
            withUnsafeMutableBytes(of: &sample) { bytes in
                let buffer = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress)
                var input = AudioBufferList(mNumberBuffers: 1, mBuffers: buffer)
                var stamp = AudioTimeStamp()
                stamp.mHostTime = firstTick + UInt64(index * 1024)
                stamp.mFlags = .hostTimeValid
                precondition(encoreCaptureIO(0, nil, &input, &stamp, nil, nil, UnsafeMutableRawPointer(ring)) == noErr)
            }
        }
        return sampleRate
    }

    func checkConnection() throws {
        precondition(Thread.isMainThread && attached)
        if let connectionError { throw connectionError }
    }

    func detach() -> Bool {
        precondition(Thread.isMainThread && attached)
        closes += 1
        attached = false
        onDetach?()
        return true
    }
}

@main
private enum CaptureChecks {
    static func main() throws {
        try sources()
        try guards()
        try watchdog()
        try lifecycle()
        print("PASS synthetic capture: process scope, self-exclusion, permissions, format, silence, delivery, rollback, 256 switches, route and process loss")
    }

    private static func sources() throws {
        let commandName = TapCatalog.commandName(getpid())
        precondition(commandName == ProcessInfo.processInfo.processName)
        let owner = TapCatalog.Owner(name: "Browser", bundleID: "org.example.Browser", path: "/Apps/Browser.app")
        func client(_ pid: pid_t, _ name: String, _ bundle: String? = nil, _ path: String? = nil) -> TapCatalog.Client {
            TapCatalog.Client(process: TapProcess(objectID: UInt32(pid) + 1000, pid: pid), name: name,
                              bundleID: bundle, path: path)
        }
        let clients = [client(30, "Audio service", nil, owner.path + "/Contents/Helpers/Audio.app"),
                       client(10, "Browser", owner.bundleID, owner.path),
                       client(20, "Helper", owner.bundleID + ".helper.renderer"),
                       client(40, "Unrelated", owner.bundleID + ".helperish"),
                       client(50, "afplay"), client(60, "afplay"), client(70, "ENCORE")]
        let choices = TapCatalog.choices(clients: clients, owners: [owner], excluding: 70)
        precondition(choices.count == 4 && !choices.contains(.system))
        precondition(choices.filter { $0.title.hasPrefix("afplay") }.count == 2)
        let browser = choices.first { $0.title == "Browser (3 processes)" }!
        let lookup = Dictionary(uniqueKeysWithValues: clients.map { ($0.process.objectID, $0.process.pid) })
        let targets = try browser.targets(ownPID: 70, ownObject: nil, lookup: { lookup[$0] })
        precondition(targets.map(\.pid) == [10, 20, 30])
        let excluded = try TapSource.system.targets(ownPID: 70, ownObject: 1070, lookup: { lookup[$0] })
        precondition(excluded == [TapProcess(objectID: 1070, pid: 70)])
        for ownObject: AudioObjectID? in [nil, 0, 1010] {
            expectFailure("Cannot exclude") {
                _ = try TapSource.system.targets(ownPID: 70, ownObject: ownObject, lookup: { lookup[$0] })
            }
        }
        for invalid in [[], [TapProcess(objectID: 1010, pid: 999)], [TapProcess(objectID: 1070, pid: 70)]] {
            expectFailure("process changed") {
                _ = try TapSource(title: "Invalid", processes: invalid).targets(ownPID: 70, ownObject: nil,
                                                                             lookup: { lookup[$0] })
            }
        }
    }

    private static func guards() throws {
        for usage: Any? in [nil, 1, "", " \n "] {
            expectFailure("NSAudioCaptureUsageDescription") { try CoreAudioTapDriver.validateUsage(usage) }
        }
        try CoreAudioTapDriver.validateUsage("Analyze permitted system audio.")
        expectFailure("unsupported") { try TapFailure.check(kAudioHardwareUnsupportedOperationError, "listen") }
        expectFailure("output changed") { try TapFailure.check(kAudioHardwareBadDeviceError, "listen") }
        expectFailure("Core Audio -1") { try TapFailure.check(-1, "listen") }
        var format = AudioStreamBasicDescription()
        format.mFormatID = kAudioFormatLinearPCM
        format.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked
        format.mChannelsPerFrame = 2
        format.mBitsPerChannel = 32
        format.mBytesPerFrame = 8
        for rate in [44_100.0, 48_000, 96_000, 192_000] {
            format.mSampleRate = rate
            precondition(CoreAudioTapDriver.validatedRate(format) == rate)
        }
        format.mFormatFlags |= kAudioFormatFlagIsNonInterleaved
        precondition(CoreAudioTapDriver.validatedRate(format) == nil)
        format.mBytesPerFrame = 4
        precondition(CoreAudioTapDriver.validatedRate(format) == 192_000)
        for rate in [0.0, 3_999, 384_001, -.infinity, .nan] {
            format.mSampleRate = rate
            precondition(CoreAudioTapDriver.validatedRate(format) == nil)
        }
        format.mSampleRate = 48_000
        format.mFormatFlags = kAudioFormatFlagIsSignedInteger
        precondition(CoreAudioTapDriver.validatedRate(format) == nil)
    }

    private static func watchdog() throws {
        var watchdog = TapWatchdog(now: 0)
        try watchdog.check(published: 0, drops: 0, now: 3.9)
        expectFailure("No audio buffers") { try watchdog.check(published: 0, drops: 0, now: 4) }
        for second in 5...60 {
            try watchdog.check(published: UInt64(second), drops: 0, now: Double(second))
        }
        expectFailure("unusable") { try watchdog.check(published: 60, drops: 100, now: 64) }
    }

    private static func lifecycle() throws {
        let driver = SyntheticDriver()
        let tap = AudioTap(driver: driver)
        let noPackets: (TapPacket) -> Void = { _ in preconditionFailure("Unexpected packet") }
        let noFailure: (String) -> Void = { error in preconditionFailure(error) }
        tap.stop()
        driver.startupError = kAudioDevicePermissionsError
        expectFailure("Screen & System Audio Recording") {
            try tap.start(source: .system, receive: noPackets, failure: noFailure)
        }
        precondition(!driver.attached && driver.closes == 1)
        driver.startupError = noErr
        for (count, rate) in [(11, 48_000.0), (1, 44_100.0)] {
            driver.buffers = count
            driver.sampleRate = rate
            let complete = DispatchSemaphore(value: 0)
            var packets: [TapPacket] = []
            let expected = min(count, Int(EncoreRingSlots))
            let earliest = CACurrentMediaTime()
            try tap.start(source: .system, receive: { packet in
                precondition(!Thread.isMainThread)
                packets.append(packet)
                if packets.count == expected { complete.signal() }
            }, failure: noFailure)
            precondition(complete.wait(timeout: .now() + 3) == .success)
            tap.stop()
            tap.stop()
            precondition(packets.count == expected)
            precondition(packets[0].hostTime >= earliest - 1e-6 && packets[0].hostTime <= CACurrentMediaTime())
            var timebase = mach_timebase_info_data_t()
            precondition(mach_timebase_info(&timebase) == KERN_SUCCESS)
            for (index, packet) in packets.enumerated() {
                let tick = driver.firstTick + UInt64(index * 1024)
                let expectedTime = Double(tick) * Double(timebase.numer) / Double(timebase.denom) / 1e9
                precondition(abs(packet.hostTime - expectedTime) < 1e-7)
                precondition(packet.sampleRate == rate && packet.samples == [Float(index) / 16])
                precondition(packet.drops == count - expected && packet.queueDepth == expected - index - 1)
            }
        }
        let entered = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        var received = 0
        driver.buffers = Int(EncoreRingSlots)
        driver.onDetach = { resume.signal() }
        try tap.start(source: .system, receive: { _ in
            received += 1
            entered.signal()
            precondition(resume.wait(timeout: .now() + 3) == .success)
        }, failure: noFailure)
        precondition(entered.wait(timeout: .now() + 3) == .success)
        tap.stop()
        precondition(received == 1)
        driver.onDetach = nil
        driver.buffers = 0
        let process = TapSource(title: "Player", processes: [TapProcess(objectID: 1024, pid: 42)])
        for index in 0..<256 {
            try tap.start(source: index.isMultiple(of: 2) ? process : .system, receive: noPackets, failure: noFailure)
        }
        tap.stop()
        precondition(driver.opens == driver.closes)
        for error in [TapFailure.sourceGone, .routeChanged] {
            driver.connectionError = error
            var failures: [String] = []
            try tap.start(source: process, receive: noPackets) { message in
                precondition(Thread.isMainThread && !driver.attached)
                failures.append(message)
            }
            let deadline = Date(timeIntervalSinceNow: 3)
            while failures.isEmpty && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            precondition(failures == [error.message] && driver.closes == driver.opens)
        }
        var last: AudioTap? = AudioTap(driver: driver)
        try last?.start(source: process, receive: noPackets, failure: noFailure)
        last = nil
        precondition(!driver.attached && driver.closes == driver.opens)
    }
}

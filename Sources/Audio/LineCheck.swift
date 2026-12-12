import CoreAudio
import Foundation
import QuartzCore

final class LineCheck {
    private let player = Process()
    private let started = CACurrentMediaTime()
    private var nextPoll = 0.0
    private var bestTempo = 0.0
    private var bestConfidence: Float = 0
    private var heardSignal = false
    private var packets = 0
    private var drops = 0
    private var stopped = false

    init() throws {
        player.executableURL = URL(fileURLWithPath:"/usr/bin/afplay")
        player.arguments = ["-v","0.25",Assets.demo.path]
        player.standardInput = FileHandle.nullDevice
        player.standardOutput = FileHandle.nullDevice
        player.standardError = FileHandle.nullDevice
        try player.run()
    }

    deinit { stop() }
    func stop() {
        guard !stopped else { return }
        stopped = true
        if player.isRunning { player.terminate() }
    }
    var finished: Bool { !player.isRunning }

    func source(at now: Double) throws -> TapSource? {
        guard player.isRunning, now - started < 5 else {
            throw SourceIssue("The soundcheck player did not open an audio output. Choose a working output and retry.")
        }
        guard now >= nextPoll else { return nil }
        nextPoll = now + 0.10
        let pid = player.processIdentifier
        guard pid > 0, let object = TapHardware.read(TapHardware.system,kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                    initial: AudioObjectID(0),pid:pid),object != kAudioObjectUnknown,
              TapHardware.processID(object) == pid,
              TapHardware.read(object,kAudioProcessPropertyIsRunningOutput,initial:UInt32(0)) == 1,
              player.isRunning else { return nil }
        return TapSource(title:"Live soundcheck · afplay",processes:[TapProcess(objectID:object,pid:pid)])
    }

    func observe(_ stats: ListeningStats, _ feature: AudioFeatures) {
        packets = max(packets,stats.packets)
        drops = max(drops,stats.drops)
        if stats.lastSignal != nil { heardSignal = true }
        if feature.confidence > bestConfidence && feature.bpm > 0 {
            bestTempo = feature.bpm
            bestConfidence = feature.confidence
        }
    }

    var report: String {
        guard finished, player.terminationReason == .exit, player.terminationStatus == 0 else {
            return "The separate player stopped early. Check your audio output and try again."
        }
        guard heardSignal else { return "No signal received from the test player. \(TapFailure.privacy)" }
        let pulse = bestConfidence >= 0.55 ? "\(Int(bestTempo.rounded())) BPM at best lock" : "No strong beat lock"
        return "Live soundcheck heard audio  ·  \(pulse)\n\(packets) packets  ·  \(drops) dropped  ·  Listening stopped"
    }
}

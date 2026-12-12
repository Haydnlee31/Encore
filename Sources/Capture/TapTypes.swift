import CoreAudio
import Foundation

struct TapSource: Equatable, Sendable {
    var title: String
    let processes: [TapProcess]?

    static var system: TapSource { TapSource() }

    private init() {
        title = "System audio (except ENCORE)"
        processes = nil
    }

    init(title: String, processes: [TapProcess]) {
        self.title = title
        self.processes = processes
    }

    func targets(ownPID: pid_t, ownObject: @autoclosure () -> AudioObjectID?,
                 lookup: (AudioObjectID) -> pid_t?) throws -> [TapProcess] {
        if let processes {
            guard !processes.isEmpty, processes.allSatisfy({ process in
                process.pid > 0 && process.pid != ownPID && process.objectID != kAudioObjectUnknown &&
                    lookup(process.objectID) == process.pid
            }) else { throw TapFailure.sourceGone }
            return processes
        }
        guard let object = ownObject(), object != kAudioObjectUnknown, lookup(object) == ownPID else {
            throw TapFailure("Cannot exclude ENCORE from the system mix. Select a specific audio process instead.")
        }
        return [TapProcess(objectID: object, pid: ownPID)]
    }
}

struct TapProcess: Equatable, Sendable {
    let objectID: AudioObjectID
    let pid: pid_t
}

struct TapPacket: Sendable {
    var samples: [Float]
    var sampleRate: Double
    var hostTime: Double
    var drops: Int
    var queueDepth: Int = 0
}

import CoreAudio
import Foundation

final class CoreAudioTapDriver: TapDriver {
    private var tap: AudioObjectID = 0
    private var aggregate: AudioObjectID = 0
    private var stream: AudioObjectID = 0
    private var output: AudioObjectID = 0
    private var outputRate: Double = 0
    private var rate: Double = 0
    private var proc: AudioDeviceIOProcID?
    private var selected: [TapProcess] = []
    private var teardownFailed = false

    func open(_ source: TapSource, ring: OpaquePointer) throws -> Double {
        guard !teardownFailed else {
            throw TapFailure("Core Audio could not release the previous input. Quit ENCORE and reopen it.")
        }
        try Self.validateUsage(Bundle.main.object(forInfoDictionaryKey: "NSAudioCaptureUsageDescription"))

        guard let output = Self.defaultOutput, output != kAudioObjectUnknown,
              let outputRate = Self.nominalRate(output), outputRate > 0 else { throw TapFailure.routeChanged }
        self.output = output
        self.outputRate = outputRate
        selected = try source.targets(ownPID: getpid(), ownObject: Self.ownObject, lookup: TapHardware.processID)
        let objects = selected.map(\.objectID)
        let description = source.processes == nil
            ? CATapDescription(stereoGlobalTapButExcludeProcesses: objects)
            : CATapDescription(stereoMixdownOfProcesses: objects)
        description.name = "ENCORE audio analysis"
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try TapFailure.check(AudioHardwareCreateProcessTap(description, &tap), "create a system audio tap")

        guard tap != kAudioObjectUnknown, let uid = TapHardware.string(tap, kAudioTapPropertyUID) else {
            throw TapFailure("The audio tap is unavailable. Start playback and select the source again.")
        }
        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "ENCORE analysis input",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: uid, kAudioSubTapDriftCompensationKey: true]]
        ]
        try TapFailure.check(AudioHardwareCreateAggregateDevice(composition as CFDictionary, &aggregate),
                             "create a private audio input")
        let streams = TapHardware.objects(aggregate, kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
        guard streams.count == 1, let stream = streams.first, let rate = Self.streamRate(stream) else {
            throw TapFailure.format
        }
        self.stream = stream
        self.rate = rate
        try TapFailure.check(AudioDeviceCreateIOProcID(aggregate, encoreCaptureCallback(), UnsafeMutableRawPointer(ring), &proc),
                             "attach the audio input")
        guard let proc else { throw TapFailure.routeChanged }
        try TapFailure.check(AudioDeviceStart(aggregate, proc), "start system audio recording")
        return rate
    }

    func checkConnection() throws {
        guard Self.defaultOutput == output, Self.nominalRate(output) == outputRate,
              Self.isAlive(output), Self.isAlive(aggregate),
              Self.streamRate(stream) == rate else { throw TapFailure.routeChanged }
        guard selected.allSatisfy({ TapHardware.processID($0.objectID) == $0.pid }) else {
            throw TapFailure.sourceGone
        }
    }

    func detach() -> Bool {
        var detached = true
        if let proc {
            let stopped = AudioDeviceStop(aggregate, proc)
            let removed = AudioDeviceDestroyIOProcID(aggregate, proc)
            detached = stopped == noErr || removed == noErr
            self.proc = nil
        }
        if aggregate != kAudioObjectUnknown {
            let destroyed = AudioHardwareDestroyAggregateDevice(aggregate)
            detached = detached || destroyed == noErr
            aggregate = 0
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = 0
        }
        selected = []
        if !detached { teardownFailed = true }
        return detached
    }

    private static var defaultOutput: AudioObjectID? {
        TapHardware.read(TapHardware.system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0))
    }

    private static var ownObject: AudioObjectID? {
        TapHardware.read(TapHardware.system, kAudioHardwarePropertyTranslatePIDToProcessObject,
                         initial: AudioObjectID(0), pid: getpid())
    }

    private static func nominalRate(_ device: AudioObjectID) -> Double? {
        TapHardware.read(device, kAudioDevicePropertyNominalSampleRate, initial: Double(0))
    }

    private static func isAlive(_ object: AudioObjectID) -> Bool {
        TapHardware.read(object, kAudioDevicePropertyDeviceIsAlive, initial: UInt32(0)) == 1
    }

    static func validateUsage(_ value: Any?) throws {
        guard let usage = value as? String, !usage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TapFailure("Missing NSAudioCaptureUsageDescription. Open the bundled ENCORE.app to listen.")
        }
    }

    private static func streamRate(_ stream: AudioObjectID) -> Double? {
        guard let format = TapHardware.read(stream, kAudioStreamPropertyVirtualFormat,
                                           initial: AudioStreamBasicDescription()) else { return nil }
        return validatedRate(format)
    }

    static func validatedRate(_ format: AudioStreamBasicDescription) -> Double? {
        let planar = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        guard format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0,
              format.mBitsPerChannel == 32, (1...2).contains(format.mChannelsPerFrame),
              format.mBytesPerFrame == (planar ? 4 : 4 * format.mChannelsPerFrame),
              (4_000...384_000).contains(format.mSampleRate) else { return nil }
        return format.mSampleRate
    }
}

import CoreAudio
import Foundation

struct TapFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }

    init(_ message: String) {
        self.message = message
    }

    static let sourceGone = TapFailure("The audio process changed or closed. Start playback and select the source again.")
    static let routeChanged = TapFailure("Audio output changed or disconnected. Choose a working output and restart listening.")
    static let format = TapFailure("Unsupported audio format. Select a standard mono or stereo output and retry.")
    static let privacy = "Check ENCORE in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen ENCORE."

    static func check(_ status: OSStatus, _ action: String) throws {
        guard status != noErr else { return }
        if status == kAudioDevicePermissionsError {
            throw TapFailure("System audio access denied. \(privacy)")
        }
        if status == kAudioHardwareBadDeviceError { throw routeChanged }
        if status == kAudioHardwareBadObjectError { throw sourceGone }
        if status == kAudioHardwareUnsupportedOperationError {
            throw TapFailure("This audio source is unsupported. Choose a different process or try a local file.")
        }
        if status == kAudioDeviceUnsupportedFormatError { throw format }
        throw TapFailure("Could not \(action) (Core Audio \(status)). \(privacy)")
    }
}

enum TapHardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func read<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                            initial: Value, pid: pid_t? = nil) -> Value? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        let expected = UInt32(MemoryLayout<Value>.size)
        var size = expected
        var value = initial
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            if var pid {
                return AudioObjectGetPropertyData(object, &address, UInt32(MemoryLayout<pid_t>.size),
                                                  &pid, &size, pointer)
            }
            return AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer)
        }
        return status == noErr && size == expected ? value : nil
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        let empty: Unmanaged<CFString>? = nil
        guard let result = read(object, selector, initial: empty) ?? nil else { return nil }
        let value = result.takeRetainedValue() as String
        return value.isEmpty ? nil : value
    }

    static func objects(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var address = address(selector, scope)
        let width = UInt32(MemoryLayout<AudioObjectID>.stride)
        for _ in 0..<2 {
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr,
                  size > 0, size % width == 0 else { return [] }
            var objects = [AudioObjectID](repeating: 0, count: Int(size / width))
            let status = objects.withUnsafeMutableBufferPointer { buffer in
                AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!)
            }
            if status == kAudioHardwareBadPropertySizeError { continue }
            guard status == noErr, size % width == 0 else { return [] }
            return Array(objects.prefix(Int(size / width)))
        }
        return []
    }

    static func processID(_ object: AudioObjectID) -> pid_t? {
        read(object, kAudioProcessPropertyPID, initial: pid_t(0))
    }
}

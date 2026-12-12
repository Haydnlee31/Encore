enum DrumVoice: String, CaseIterable, Codable, Sendable {
    case kick, snare, hat, openHat, crash, tomLow, tomHigh
}

struct DrumHit: Codable, Sendable {
    var time: Double
    var voice: DrumVoice
    var strength: Float
    var confidence: Float
}

struct AudioFeatures: Codable, Sendable {
    var time: Double = 0
    var bpm: Double = 0
    var phase: Double = 0
    var confidence: Float = 0
    var rms: Float = 0
    var loudness: Float = 0
    var low: Float = 0
    var mid: Float = 0
    var high: Float = 0
    var flux: Float = 0
    var bass: Float = 0
    var guitar: Float = 0
    var vocal: Float = 0
    var keys: Float = 0
    var pitchHz: Float = 0
    var isSilent = true
    var hits: [DrumHit] = []
    var alternateBPM: Double = 0
    var tempoAmbiguity: Float = 0
    var bassHz: Float = 0
    var pitchConfidence: Float = 0
    var harmonicLayers: Float = 0
}

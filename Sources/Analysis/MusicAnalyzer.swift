import Foundation

final class MusicAnalyzer {
    private let sampleRate: Double
    private let hop: Int
    private let dcCoefficient: Float
    private let short: AnalysisSpectrum
    private let long: AnalysisSpectrum
    private var history: [Float]
    private var cursor = 0
    private var sampleCount: Int64 = 0
    private var hopPosition = 0
    private var previousInput: Float = 0
    private var previousOutput: Float = 0
    private var hopPower: Float = 0
    private var hopPeak: Float = 0
    private var recentPower = [Float](repeating: 0, count: 4)
    private var recentPeaks = [Float](repeating: 0, count: 4)
    private var step = 0
    private var silent = true
    private var quietTime: Double = 0
    private var attack: AttackMeter
    private var percussion: PercussionDetector
    private var roles = TonalEvidence()
    private var pulse = PulseTracker()
    private var level: RelativeMeter
    private var low: RelativeMeter
    private var mid: RelativeMeter
    private var high: RelativeMeter

    init(sampleRate: Double) {
        let rate = (4_000...384_000).contains(sampleRate) ? sampleRate : 48_000
        self.sampleRate = rate
        hop = Int((rate * 0.005).rounded())
        dcCoefficient = Float(exp(-2 * .pi * 15 / rate))
        let length = 1 << Int(log2(rate * 0.022).rounded())
        short = AnalysisSpectrum(sampleRate: rate, length: length, padding: 2)
        long = AnalysisSpectrum(sampleRate: rate, length: length * 4)
        history = .init(repeating: 0, count: long.length * 2)
        attack = AttackMeter(short)
        percussion = PercussionDetector(window: Double(length) / rate)
        let interval = Double(hop) / rate
        level = RelativeMeter(hop: interval, attack: 0.035, fall: 0.18, floor: 0.026)
        low = RelativeMeter(hop: interval, attack: 0.012, fall: 0.095, floor: 0.012)
        mid = RelativeMeter(hop: interval, attack: 0.011, fall: 0.085, floor: 0.011)
        high = RelativeMeter(hop: interval, attack: 0.007, fall: 0.07, floor: 0.006)
    }

    func process(_ samples: [Float]) -> [AudioFeatures] {
        var frames: [AudioFeatures] = []
        frames.reserveCapacity((samples.count + hopPosition) / hop)
        for sample in samples {
            let input = sample.isFinite ? min(4, max(-4, sample)) : 0
            let filtered = input - previousInput + dcCoefficient * previousOutput
            previousInput = input
            previousOutput = abs(filtered) < 1e-20 ? 0 : filtered
            history[cursor] = filtered
            history[cursor + long.length] = filtered
            cursor = (cursor + 1) & (long.length - 1)
            hopPower += filtered * filtered
            hopPeak = max(hopPeak, abs(input))
            hopPosition += 1
            if hopPosition == hop {
                sampleCount += Int64(hop)
                recentPower[step] = hopPower / Float(hop)
                recentPeaks[step] = hopPeak
                step = (step + 1) & 3
                frames.append(analyzeHop())
                hopPower = 0
                hopPeak = 0
                hopPosition = 0
            }
        }
        return frames
    }

    private func analyzeHop() -> AudioFeatures {
        var frame = AudioFeatures()
        let interval = Double(hop) / sampleRate
        frame.time = Double(sampleCount) / sampleRate
        frame.rms = sqrtf(recentPower.reduce(0, +) * 0.25)
        if frame.rms >= 0.00045 { silent = false }
        quietTime = frame.rms < 0.00019 ? quietTime + interval : 0
        let window = Double(short.length) / sampleRate
        if !silent, quietTime >= 0.070 {
            silent = true
            roles = TonalEvidence()
            percussion = PercussionDetector(window: window)
        }
        frame.isSilent = silent
        let loudness = level.update(frame.rms)
        if silent {
            _ = low.update(0)
            _ = mid.update(0)
            _ = high.update(0)
            pulse.update(&frame, flux: 0, reference: level.peak, delay: window * 0.31)
            return frame
        }
        let end = long.length + cursor
        short.update(from: history, end: end)
        var spectrum = attack.measure(short)
        spectrum.crest = recentPeaks.max() ?? 0
        frame.loudness = loudness
        frame.low = low.update(spectrum.bottom)
        frame.mid = mid.update(spectrum.middle)
        frame.high = high.update(spectrum.air)
        frame.flux = analysisUnit(spectrum.flux * 3.3 / level.peak)
        frame.hits = percussion.process(spectrum, at: frame.time, reference: level.peak)
        pulse.update(&frame, flux: spectrum.flux, reference: level.peak, delay: window * 0.31)
        if step == 0 {
            long.update(from: history, end: end)
            roles.update(long, time: frame.time, interval: Float(interval * 4))
        }
        roles.apply(to: &frame)
        return frame
    }
}

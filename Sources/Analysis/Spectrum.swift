import Accelerate
import Foundation

func analysisUnit(_ value: Float) -> Float {
    min(1, max(0, value))
}

func analysisPeakOffset(_ left: Float, _ center: Float, _ right: Float) -> Float {
    guard center > 0 else { return 0 }
    let before = logf(max(1e-6, left / center))
    let after = logf(max(1e-6, right / center))
    return min(0.5, max(-0.5, 0.5 * (before - after) / min(-1e-6, before + after)))
}

final class AnalysisSpectrum {
    let length: Int
    let binHz: Float
    private let setup: FFTSetup
    private let exponent: vDSP_Length
    private let window: [Float]
    private var real: [Float]
    private var imaginary: [Float]
    private(set) var magnitude: [Float]

    init(sampleRate: Double, length: Int, padding: Int = 1) {
        self.length = length
        let size = length * padding
        binHz = Float(sampleRate) / Float(size)
        exponent = vDSP_Length(size.trailingZeroBitCount)
        setup = vDSP_create_fftsetup(exponent, FFTRadix(kFFTRadix2))!
        real = .init(repeating: 0, count: size)
        imaginary = real
        magnitude = .init(repeating: 0, count: size / 2)
        let scale = 4 / sqrtf(Float(3 * size * length))
        window = (0..<length).map { index in
            0.5 * scale * (1 - cosf(2 * .pi * Float(index) / Float(length)))
        }
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    func update(from history: [Float], end: Int) {
        let size = real.count
        history.withUnsafeBufferPointer { samples in
            real.withUnsafeMutableBufferPointer { realBuffer in
                imaginary.withUnsafeMutableBufferPointer { imaginaryBuffer in
                    let input = samples.baseAddress! + end - length
                    let output = realBuffer.baseAddress!
                    vDSP_vmul(input, 1, window, 1, output, 1, vDSP_Length(length))
                    if size > length {
                        vDSP_vclr(output + length, 1, vDSP_Length(size - length))
                    }
                    vDSP_vclr(imaginaryBuffer.baseAddress!, 1, vDSP_Length(size))
                    var split = DSPSplitComplex(realp: output, imagp: imaginaryBuffer.baseAddress!)
                    vDSP_fft_zip(setup, &split, 1, exponent, FFTDirection(FFT_FORWARD))
                    vDSP_zvabs(&split, 1, &magnitude, 1, vDSP_Length(size / 2))
                }
            }
        }
        magnitude[0] *= 0.70710678
    }
}

struct AttackSpectrum {
    var crest: Float = 0
    var sub: Float = 0
    var drumBody: Float = 0
    var tone: Float = 0
    var snap: Float = 0
    var air: Float = 0
    var shimmer: Float = 0
    var snapSpread: Float = 0
    var airSpread: Float = 0
    var lowPeak: Float = 0
    var flux: Float = 0
    var bottom: Float { hypotf(sub, drumBody) }
    var middle: Float { hypotf(tone, snap) }
}

struct AttackMeter {
    private let boundaries: [Int]
    private let shimmerBin: Int
    private var previous: [Float]

    init(_ spectrum: AnalysisSpectrum) {
        let end = spectrum.magnitude.count
        shimmerBin = min(end, Int(9_000 / spectrum.binHz))
        boundaries = [0, 130, 300, 850, 3900, 16_000].map { frequency in
            min(end, Int(ceilf(frequency / spectrum.binHz)))
        }
        previous = .init(repeating: 0, count: end)
    }

    mutating func measure(_ spectrum: AnalysisSpectrum) -> AttackSpectrum {
        let bins = spectrum.magnitude
        var result = AttackSpectrum()
        var change: Float = 0
        var peak = 1
        for band in 0..<5 {
            let range = boundaries[band]..<boundaries[band + 1]
            var power: Float = 0
            var total: Float = 0
            for index in range {
                let amplitude = bins[index]
                power += amplitude * amplitude
                if index >= shimmerBin { result.shimmer += amplitude * amplitude }
                total += amplitude
                let prior = max(previous[index], previous[max(0, index - 1)], previous[min(bins.count - 1, index + 1)])
                let rise = max(0, amplitude - prior)
                change += rise * rise
                if band < 2, amplitude > bins[peak], index > 0 { peak = index }
            }
            let spread = total * total / max(1e-12, power * Float(range.count))
            switch band {
            case 0: result.sub = sqrtf(power)
            case 1: result.drumBody = sqrtf(power)
            case 2: result.tone = sqrtf(power)
            case 3:
                result.snap = sqrtf(power)
                result.snapSpread = spread
            default:
                result.air = sqrtf(power)
                result.airSpread = spread
            }
        }
        let offset = analysisPeakOffset(bins[peak - 1], bins[peak], bins[peak + 1])
        result.lowPeak = (Float(peak) + offset) * spectrum.binHz
        result.shimmer = sqrtf(result.shimmer)
        result.flux = sqrtf(change)
        previous.withUnsafeMutableBufferPointer { buffer in
            bins.withUnsafeBufferPointer { source in buffer.baseAddress!.update(from: source.baseAddress!, count: source.count) }
        }
        return result
    }
}

struct RelativeMeter {
    private(set) var peak: Float = 0.015
    private(set) var value: Float = 0
    private let release: Float
    private let attack: Float
    private let fall: Float
    private let floor: Float

    init(hop: Double, attack: Double, fall: Double, floor: Float) {
        release = Float(exp(-hop / 3.5))
        self.attack = Float(1 - exp(-hop / attack))
        self.fall = Float(1 - exp(-hop / fall))
        self.floor = floor
    }

    mutating func update(_ input: Float) -> Float {
        peak = max(input, floor, peak * release)
        let relative = sqrtf(analysisUnit(input / peak))
        let target = relative * min(1, sqrtf(input / floor))
        value += (target - value) * (target > value ? attack : fall)
        return value
    }
}

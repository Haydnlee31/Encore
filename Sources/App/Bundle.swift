import AppKit
import MetalKit

enum Assets {
    static func url(_ name: String) -> URL {
        if let location = Bundle.main.resourceURL?.appendingPathComponent(name),
           FileManager.default.fileExists(atPath: location.path) { return location }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/\(name)")
    }
    static var demo: URL { url("Soundcheck.wav") }
    static var nocturne: URL { url("AfterRain.wav") }
    static var shader: URL { url("Velvet.metal") }
}

struct Arguments {
    var values = Array(CommandLine.arguments.dropFirst())
    func has(_ key: String) -> Bool { values.contains(key) }
    func value(_ key: String) -> String? {
        guard let index = values.firstIndex(of: key), index + 1 < values.count else { return nil }
        return values[index + 1]
    }
    func number(_ key: String, _ fallback: Double) -> Double { value(key).flatMap(Double.init) ?? fallback }
    var file: URL { value("--file").map { URL(fileURLWithPath: $0) } ?? (has("--nocturne") ? Assets.nocturne : Assets.demo) }
}

final class Sampler: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    private let capacity = 131072
    private var counter = 0
    private var total: Double = 0
    private var peak: Double = 0
    func add(_ value: Double) {
        guard value.isFinite && value >= 0 else { return }
        lock.withLock {
            if values.count < capacity { values.append(value) }
            else { values[counter % capacity] = value }
            counter += 1
            total += value
            peak = max(peak,value)
        }
    }
    var latest: Double { lock.withLock { counter > 0 ? values[(counter-1) % values.count] : 0 } }
    func report() -> String {
        lock.withLock {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return "no samples" }
            func percentile(_ amount: Double) -> Double { sorted[Int(Double(sorted.count-1) * amount)] }
            return String(format:"n=%d mean=%.3f p50=%.3f p95=%.3f p99=%.3f max=%.3f",counter,total / Double(counter),percentile(0.50),percentile(0.95),percentile(0.99),peak)
        }
    }
}

final class DisplayClock: @unchecked Sendable {
    let interval = Sampler()
    let latency = Sampler()
    let residual = Sampler()
    private let lock = NSLock()
    private var previous = 0.0
    private var estimate = 1.0/60
    private var skipped = 0
    private var frames = 0
    private var trace: [String] = []
    var delay: Double { lock.withLock { estimate } }

    func displayed(_ stamp: Double, submitted: Double, lead: Double, local: Bool, row: String?) {
        lock.withLock {
            if let row, trace.count < 131072 { trace.append("\(row),\(stamp),\(lead)\n") }
            guard stamp > previous, stamp > 0 else { skipped += 1; return }
            if previous > 0 { interval.add((stamp - previous)*1000) }
            previous = stamp
            frames += 1
            let delay = stamp-submitted
            latency.add(delay*1000)
            if local { residual.add(abs(delay-lead)*1000) }
            if (0.001...0.075).contains(delay) { estimate += min(0.012,max(-0.012,delay-estimate))*0.12 }
        }
    }

    func summary() -> String {
        lock.withLock {
            "Presented \(frames) · zero or stale timestamp \(skipped)\nPresent interval ms \(interval.report())\nFrame start to present ms \(latency.report())\nAbsolute local display prediction error ms \(residual.report())"
        }
    }

    func write(to path: String) throws {
        let lines = lock.withLock { trace }
        let header = "frame,host,playhead,visualTime,userOffset,ahead,analysisMs,outputMs,chapter,poseClock,presented,displayLead\n"
        try (header + lines.joined()).write(toFile:path,atomically:true,encoding:.utf8)
    }
}

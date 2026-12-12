import Foundation

struct Fingering {
    private(set) var fret = 5
    private(set) var string = 1
    static let tuning = [28,33,38,43]

    mutating func move(to frequency: Float) {
        guard (40...240).contains(frequency) else { return }
        let note = Int(round(69 + 12 * log2(frequency / 440)))
        var best = Float.infinity
        var choice = (string,fret)
        for (index,open) in Self.tuning.enumerated() {
            let offset = note - open
            guard (0...15).contains(offset) else { continue }
            let travel = Float(abs(fret-offset)) + Float(abs(index-string)) * 1.15
            let cost = travel + Float(abs(offset-6)) * 0.22
            if cost < best { best = cost; choice = (index,offset) }
        }
        (string,fret) = choice
    }

    static func neck(_ fret: Float, bass: Bool) -> Float {
        let nut: Float = bass ? 1.026 : 0.926
        return (nut + 0.235) * exp2(-fret/12) - 0.235
    }
}

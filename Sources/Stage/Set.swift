import Foundation
import simd

enum Finish: Float {
    case paint, plush, metal, wood, vinyl, glow, rug, speaker, glass, paper, ceramic, concrete, printed, bulb, velvet, leather
    case aged, rain, masonry, district, enamel, lunar, cord
}

struct Ink {
    let color: Quad
    let finish: Float

    init(_ hex: Int, _ surface: Finish = .paint, _ light: Float = 0) {
        let red = Float((hex >> 16) & 255) / 255
        let green = Float((hex >> 8) & 255) / 255
        let blue = Float(hex & 255) / 255
        color = Quad(red, green, blue, light)
        finish = surface.rawValue
    }

    static let ink = Ink(0x201929, .vinyl)
    static let chrome = Ink(0xb7b3b1, .metal)
    static let brass = Ink(0xe6a751, .metal)
    static let rubber = Ink(0x191724, .vinyl)
    static let bone = Ink(0xffebc9, .ceramic)
    static let walnut = Ink(0x673b2e, .wood)
    static let steel = Ink(0x46445a, .metal)
    static let lens = Ink(0x211a26, .glass)
}

struct Instance {
    var model: Transform
    var color: Quad
    var surface: Quad
}

final class SetBuilder {
    var batches = Array(repeating: [Instance](), count: Mesh.allCases.count)
    var space = identity
    var detail: Float = 1

    func reset() {
        for index in batches.indices { batches[index].removeAll(keepingCapacity: true) }
        space = identity
    }

    func group(_ transform: Transform, _ draw: () -> Void) {
        let previous = space
        space = space * transform
        draw()
        space = previous
    }

    func put(_ mesh: Mesh, _ center: Vec, _ size: Vec, _ ink: Ink,
             _ rotation: Transform = identity, radius: Float = 0, tag: Float = 0) {
        let matrix = space * shift(center) * rotation * resize(size)
        batches[mesh.rawValue].append(Instance(model: matrix, color: ink.color,
                                              surface: Quad(ink.finish, radius, tag, 0)))
    }

    func sculpt(_ mesh: Mesh, _ center: Vec, _ ink: Ink, _ rotation: Transform = identity,
                scale: Vec = Vec(repeating: 1), accent: Int = 0) {
        put(mesh,center,scale,ink,rotation,tag: Float(accent))
    }

    func box(_ center: Vec, _ size: Vec, _ ink: Ink, _ radius: Float = 0, _ rotation: Transform = identity) {
        put(radius > 0 ? .pillow : .box, center, size, ink, rotation, radius: radius)
    }

    func ball(_ center: Vec, _ size: Vec, _ ink: Ink, _ rotation: Transform = identity) {
        put(size.max() * detail < 0.225 ? .bead : .ball, center, size, ink, rotation)
    }

    func can(_ center: Vec, _ width: Float, _ height: Float, _ ink: Ink, _ rotation: Transform = identity) {
        put(width * detail < 0.115 ? .tube : .barrel, center, Vec(width,height,width), ink, rotation)
    }

    func rod(_ start: Vec, _ end: Vec, _ width: Float, _ ink: Ink) {
        let length = distance(start,end)
        guard length > 0.00001 else { return }
        put(.tube, (start + end) * 0.5, Vec(width,length,width), ink, orient(end - start))
    }

    func rope(_ points: [Vec], _ width: Float, _ ink: Ink, joints: Bool = true) {
        for index in points.indices.dropFirst() {
            rod(points[index - 1], points[index], width, ink)
            if joints && index + 1 < points.count { ball(points[index], Vec(repeating: width), ink) }
        }
    }

    func curve(_ start: Vec, _ first: Vec, _ second: Vec, _ end: Vec, _ width: Float, _ ink: Ink, steps: Int = 12) {
        var previous = start
        for index in 1...steps {
            let amount = Float(index) / Float(steps)
            let other = 1 - amount
            let point = start * (other * other * other) + first * (3 * amount * other * other)
                + second * (3 * amount * amount * other) + end * (amount * amount * amount)
            rod(previous,point,width,ink)
            previous = point
        }
    }
}

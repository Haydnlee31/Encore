import Foundation
import simd

enum Mesh: Int, CaseIterable {
    case box, pillow, ball, bead, barrel, tube, hoop, ring, point, dome, cymbal, guitar, bass, pick, star
    case bearHead, woolCap, woolBand, foxHead, foxEar, forelock, foxTail, catHead, catEar, catTail
    case rabbitHead, rabbitEar, beret, sash, jersey, boot, sole, trouser, mitten, cup, marquee
    case ticket, beam, fleck
}

struct Vertex {
    var position: Quad
    var normal: Quad
}

struct Geometry {
    var vertices: [Vertex] = []
    var indices: [UInt16] = []

    init(_ mesh: Mesh, workshop: [String:Geometry]) throws {
        switch mesh {
        case .ticket, .beam, .fleck:
            for height: Float in [-0.5,0.5] {
                for across: Float in [-0.5,0.5] { add(Vec(across,height,0),axisZ) }
            }
            cell(0,2)
        case .box: cube(steps: 0)
        case .pillow: cube(steps: 3)
        case .ball, .bead:
            let count = mesh == .ball ? 20 : 9
            lathe((0...count).map { index in
                let angle = .pi * (Float(index) / Float(count) - 0.5)
                return Quad(0.5 * cos(angle), 0.5 * sin(angle), cos(angle), sin(angle))
            }, sides: mesh == .ball ? 32 : 14)
        case .tube, .barrel:
            let edge: Float = mesh == .barrel ? 0.055 : 0.001
            let radius = 0.5 - edge
            lathe([Quad(0,-0.5,0,-1), Quad(radius,-0.5,0,-1), Quad(0.5,-radius,1,0),
                   Quad(0.5,radius,1,0), Quad(radius,0.5,0,1), Quad(0,0.5,0,1)],
                  sides: mesh == .barrel ? 40 : 12)
        case .hoop, .ring:
            let thickness: Float = mesh == .hoop ? 0.027 : 0.072
            lathe((0...10).map { index in
                let angle = tau * Float(index) / 10
                return Quad(0.5 - thickness + thickness * cos(angle), 0.5 * sin(angle),
                            cos(angle), 2 * thickness * sin(angle))
            }, sides: mesh == .hoop ? 48 : 26)
        case .point:
            lathe([Quad(0,-0.5,0,-1), Quad(0.43,-0.5,0,-1), Quad(0.5,-0.38,1,0.1),
                   Quad(0.42,-0.15,1,0.5), Quad(0.17,0.32,1,0.65), Quad(0.065,0.47,0.7,0.7),
                   Quad(0,0.5,0,1)], sides: 24)
        case .dome:
            lathe([Quad(0,0,0,-1), Quad(0.5,0,0,-1)] + (0...12).map { index in
                let angle = Float.pi * Float(index) / 24
                return Quad(0.5 * cos(angle), 0.5 * sin(angle), cos(angle), sin(angle))
            }, sides: 32)
        case .cymbal:
            lathe([Quad(0,-0.05,0,-1), Quad(0.44,-0.32,0,-1), Quad(0.5,-0.32,1,-0.2),
                   Quad(0.5,-0.24,0.16,1), Quad(0.13,0.04,0.7,1), Quad(0.08,0.38,1,0.6),
                   Quad(0.044,0.46,0.1,1), Quad(0,0.46,0,1)], sides: 56)
        case .guitar, .bass, .pick:
            let outline: [SIMD2<Float>]
            if mesh == .guitar {
                outline = [ .init(-0.55,0), .init(-0.5,-0.36), .init(-0.2,-0.51), .init(0.1,-0.29),
                            .init(0.29,-0.42), .init(0.55,-0.28), .init(0.24,-0.17), .init(0.41,0),
                            .init(0.28,0.18), .init(0.60,0.31), .init(0.22,0.43), .init(0,0.32),
                            .init(-0.26,0.55), .init(-0.51,0.35) ]
            } else if mesh == .bass {
                outline = [ .init(-0.54,0), .init(-0.42,-0.39), .init(-0.18,-0.53), .init(0.03,-0.30),
                            .init(0.32,-0.43), .init(0.54,-0.26), .init(0.27,-0.17), .init(0.35,0),
                            .init(0.32,0.18), .init(0.7,0.29), .init(0.42,0.46), .init(0.06,0.33),
                            .init(-0.21,0.54), .init(-0.52,0.34) ]
            } else {
                outline = [ .init(-0.46,0), .init(-0.29,-0.41), .init(0.21,-0.37), .init(0.5,0),
                            .init(0.21,0.37), .init(-0.29,0.41) ]
            }
            extrude(smooth(outline, steps: 3))
        case .star:
            extrude((0..<10).map { index in
                let angle = Float.pi/2 + Float(index)*tau/10
                return SIMD2<Float>(cos(angle),sin(angle)) * (index % 2 == 0 ? 0.5 : 0.235)
            })
        default:
            guard let imported = workshop[String(describing: mesh)] else { throw RenderError.unavailable("Missing Blender part: \(mesh). Rebuild ENCORE.") }
            self = imported
        }
    }

    init(vertices: [Vertex], indices: [UInt16]) {
        self.vertices = vertices
        self.indices = indices
    }

    private mutating func add(_ position: Vec, _ normal: Vec, _ rounded: Float = 0) {
        vertices.append(Vertex(position: Quad(position, rounded), normal: Quad(normalize(normal), 0)))
    }

    private mutating func cell(_ base: UInt16, _ stride: UInt16) {
        indices += [base, base + 1, base + stride, base + 1, base + stride + 1, base + stride]
    }

    private mutating func cube(steps: Int) {
        let coordinates = (0...steps).map { Float($0) / Float(max(1,steps)) }
        let grid = (coordinates.reversed().map { (-Float(1), -$0) } + coordinates.map { (Float(1), $0) })
        for face in [axisZ, -axisZ, axisX, -axisX, axisY, -axisY] {
            let right = abs(face.y) > 0.8 ? axisX : cross(axisY,face)
            let up = cross(face,right)
            for (row, vertical) in grid.enumerated() {
                for (column, horizontal) in grid.enumerated() {
                    if row + 1 < grid.count && column + 1 < grid.count {
                        cell(UInt16(vertices.count),UInt16(grid.count))
                    }
                    let corner = face + right * horizontal.0 + up * vertical.0
                    add(corner * 0.5, face + right * horizontal.1 + up * vertical.1, steps > 0 ? 1 : 0)
                }
            }
        }
    }

    private mutating func lathe(_ profile: [Quad], sides: Int) {
        for (row, point) in profile.enumerated() {
            for index in 0...sides {
                if row + 1 < profile.count && index < sides {
                    cell(UInt16(vertices.count),UInt16(sides + 1))
                }
                let angle = Float(index) * tau / Float(sides)
                let radial = Vec(sin(angle),0,cos(angle))
                add(radial * point.x + axisY * point.y, radial * point.z + axisY * point.w)
            }
        }
    }

    private func smooth(_ points: [SIMD2<Float>], steps: Int) -> [SIMD2<Float>] {
        var path = points
        for _ in 0..<steps {
            var next: [SIMD2<Float>] = []
            for index in path.indices {
                let start = path[index]
                let end = path[(index + 1) % path.count]
                next.append(start * 0.8 + end * 0.2)
                next.append(start * 0.2 + end * 0.8)
            }
            path = next
        }
        return path
    }

    private mutating func extrude(_ points: [SIMD2<Float>]) {
        let profile: [Quad] = [Quad(0,-0.5,0,-1), Quad(0.93,-0.5,0,-1), Quad(1,-0.34,1,0),
                               Quad(1,0.34,1,0), Quad(0.93,0.5,0,1), Quad(0,0.5,0,1)]
        for (row, edge) in profile.enumerated() {
            for index in 0...points.count {
                if row + 1 < profile.count && index < points.count {
                    cell(UInt16(vertices.count),UInt16(points.count + 1))
                }
                let point = points[index % points.count]
                let tangent = normalize(points[(index+1) % points.count] - points[(index+points.count-1) % points.count])
                let normal = Vec(tangent.y, -tangent.x, 0)
                add(Vec(point * edge.x, edge.y), normal * edge.z + axisZ * edge.w)
            }
        }
    }
}

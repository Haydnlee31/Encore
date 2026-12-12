import Foundation
import simd

typealias Vec = SIMD3<Float>
typealias Quad = SIMD4<Float>
typealias Transform = simd_float4x4

let identity = matrix_identity_float4x4
let axisX = Vec(1, 0, 0)
let axisY = Vec(0, 1, 0)
let axisZ = Vec(0, 0, 1)
let tau = Float.pi * 2

func blink(_ clock: Float, phase: Float) -> Float {
    let time = clock + phase
    let cycle = floor(time / 4.6)
    let offset = time - cycle * 4.6
    let center = 1 + noise(Int(cycle) + Int(phase * 103)) * 2.9
    return ramp(0.018,0.094,abs(offset - center))
}

@inline(__always) func unit(_ value: Float) -> Float { min(max(value, 0), 1) }
@inline(__always) func blend(_ start: Float, _ end: Float, _ amount: Float) -> Float {
    start + (end - start) * amount
}
@inline(__always) func blend(_ start: Vec, _ end: Vec, _ amount: Float) -> Vec {
    start + (end - start) * amount
}
func ease(_ value: Float) -> Float {
    let phase = unit(value)
    return phase * phase * (3 - 2 * phase)
}
func ramp(_ start: Float, _ end: Float, _ value: Float) -> Float {
    ease((value - start) / (end - start))
}
func noise(_ seed: Int) -> Float {
    var bits = UInt32(truncatingIfNeeded: seed) &+ 0x9e3779b9
    bits = (bits ^ (bits >> 16)) &* 0x7feb352d
    bits = (bits ^ (bits >> 15)) &* 0x846ca68b
    return Float((bits ^ (bits >> 16)) & 0xffffff) / 16777216
}
func shift(_ position: Vec) -> Transform {
    var matrix = identity
    matrix.columns.3 = Quad(position, 1)
    return matrix
}
func resize(_ size: Vec) -> Transform { Transform(diagonal: Quad(size, 1)) }
func spin(_ angle: Float, _ axis: Vec) -> Transform {
    Transform(simd_quatf(angle: angle, axis: axis))
}
func tilt(_ angle: Float) -> Transform { spin(angle, axisX) }
func turn(_ angle: Float) -> Transform { spin(angle, axisY) }
func roll(_ angle: Float) -> Transform { spin(angle, axisZ) }
func orient(_ direction: Vec) -> Transform {
    Transform(simd_quatf(from: axisY, to: normalize(direction)))
}
extension Transform {
    func point(_ position: Vec) -> Vec {
        let result = self * Quad(position, 1)
        return Vec(result.x, result.y, result.z)
    }
    var origin: Vec { Vec(columns.3.x, columns.3.y, columns.3.z) }
}

struct Lens {
    var eye = Vec(0, 3.3, 8.4)
    var target = Vec(0, 1.45, 0)
    var fov: Float = 0.60

    func matrix(aspect: Float) -> Transform {
        let height = 1 / tan(fov / 2)
        let near: Float = 0.045
        let far: Float = 85
        let depth = far / (near - far)
        let projection = Transform(Quad(height/aspect, 0, 0, 0), Quad(0, height, 0, 0),
                                   Quad(0, 0, depth, -1), Quad(0, 0, near * depth, 0))
        return projection * lookAt(eye, target)
    }
}

func lookAt(_ eye: Vec, _ target: Vec) -> Transform {
    let back = normalize(eye - target)
    let right = normalize(cross(axisY, back))
    let up = cross(back, right)
    let basis = Transform(Quad(right, 0), Quad(up, 0), Quad(back, 0), Quad(0, 0, 0, 1))
    return basis.transpose * shift(-eye)
}

func lightMatrix(_ direction: Vec) -> Transform {
    let center = Vec(0, 0.9, 0)
    let view = lookAt(center + normalize(direction) * 12, center)
    var projection = Transform(diagonal: Quad(1/6.3, 1/5.1, -1/24, 1))
    projection.columns.3.z = 0
    return projection * view
}

import AppKit
import MetalKit
import simd

struct Lighting {
    var time: Float = 0
    var arena: Float = 0
    var build: Float = 0
    var beat: Float = 0
    var pulse: Float = 0
    var stars: Float = 0
    var gentle: Float = 0
    var motif: Float = 0
    var rhythm = Quad.zero
    var concert = Quad.zero
    var timbre = Quad.zero
    var transparent = false
    var exposure: Float = 1
}

private struct Uniforms {
    var camera: Transform
    var light: Transform
    var inverse: Transform
    var eye: Quad
    var sun: Quad
    var show: Quad
    var feel: Quad
    var display: Quad
    var rhythm: Quad
    var concert: Quad
    var timbre: Quad
}

enum RenderError: LocalizedError {
    case unavailable(String)
    var errorDescription: String? {
        switch self { case .unavailable(let reason): return reason }
    }
}

private struct BufferMesh {
    let vertices: MTLBuffer
    let indices: MTLBuffer
    let count: Int
}

private final class Targets {
    let color: MTLTexture
    let depth: MTLTexture
    let multisample: MTLTexture?
    let blurA: MTLTexture
    let blurB: MTLTexture
    let shade: MTLTexture

    init(_ device: MTLDevice, width: Int, height: Int, samples: Int, shadowSize: Int) throws {
        func texture(_ format: MTLPixelFormat, _ wide: Int, _ high: Int,
                     msaa: Int = 1, transient: Bool = false) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: wide, height: high, mipmapped: false)
            descriptor.textureType = msaa > 1 ? .type2DMultisample : .type2D
            descriptor.sampleCount = msaa
            descriptor.storageMode = transient && device.hasUnifiedMemory ? .memoryless : .private
            descriptor.usage = transient ? [.renderTarget] : [.renderTarget, .shaderRead]
            guard let result = device.makeTexture(descriptor: descriptor) else {
                throw RenderError.unavailable("Metal could not allocate a \(wide)×\(high) render target.")
            }
            return result
        }
        color = try texture(.rgba16Float, width, height)
        depth = try texture(.depth32Float, width, height, msaa: samples, transient: true)
        multisample = samples > 1 ? try texture(.rgba16Float, width, height, msaa: samples, transient: true) : nil
        blurA = try texture(.rgba16Float, max(1, width/4), max(1, height/4))
        blurB = try texture(.rgba16Float, max(1, width/4), max(1, height/4))
        shade = try texture(.depth32Float, shadowSize, shadowSize)
    }
}

final class StageRenderer {
    let device: MTLDevice
    let samples: Int
    private let queue: MTLCommandQueue
    private let base: MTLRenderPipelineState
    private let shadow: MTLRenderPipelineState
    private let highlight: MTLRenderPipelineState
    private let soften: MTLRenderPipelineState
    private let composite: MTLRenderPipelineState
    private let crowd: MTLRenderPipelineState
    private let shafts: MTLRenderPipelineState
    private let twinkle: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let readDepth: MTLDepthStencilState
    private let meshes: [BufferMesh]
    private let buffers: [MTLBuffer]
    private let slots = DispatchSemaphore(value: 3)
    private var frameIndex = 0
    private var targets: Targets?
    private let capacity = 32768
    private var draws: [(index: Int, start: Int, count: Int)] = []
    private(set) var instances = 0
    private(set) var missedFrames = 0

    init(device: MTLDevice, shader: URL, samples: Int = 4) throws {
        self.device = device
        let sampleCount = device.supportsTextureSampleCount(samples) ? samples : 1
        self.samples = sampleCount
        guard let queue = device.makeCommandQueue() else { throw RenderError.unavailable("Metal queue unavailable.") }
        self.queue = queue
        let library = try device.makeLibrary(source: String(contentsOf: shader, encoding: .utf8), options: nil)
        func pipeline(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat,
                      depth: Bool = false, msaa: Int = 1, additive: Bool = false) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment ?? vertex
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            if let fragment {
                descriptor.fragmentFunction = library.makeFunction(name: fragment)
                descriptor.colorAttachments[0].pixelFormat = format
                if additive, let attachment = descriptor.colorAttachments[0] {
                    attachment.isBlendingEnabled = true
                    attachment.sourceRGBBlendFactor = .one
                    attachment.destinationRGBBlendFactor = .one
                    attachment.sourceAlphaBlendFactor = .zero
                    attachment.destinationAlphaBlendFactor = .one
                }
            }
            descriptor.depthAttachmentPixelFormat = depth ? .depth32Float : .invalid
            descriptor.rasterSampleCount = msaa
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        base = try pipeline("place", "material", .rgba16Float, depth: true, msaa: sampleCount)
        crowd = try pipeline("seat", "spectator", .rgba16Float, depth: true, msaa: sampleCount)
        shafts = try pipeline("projector", "scatter", .rgba16Float, depth: true, msaa: sampleCount, additive: true)
        twinkle = try pipeline("seat", "starLight", .rgba16Float, depth: true, msaa: sampleCount, additive: true)
        shadow = try pipeline("castShadow", nil, .invalid, depth: true)
        highlight = try pipeline("canvas", "highlight", .rgba16Float)
        soften = try pipeline("canvas", "soften", .rgba16Float)
        composite = try pipeline("canvas", "composite", .bgra8Unorm)
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.isDepthWriteEnabled = true
        descriptor.depthCompareFunction = .less
        guard let state = device.makeDepthStencilState(descriptor: descriptor) else {
            throw RenderError.unavailable("No depth state.")
        }
        depth = state
        descriptor.isDepthWriteEnabled = false
        guard let passive = device.makeDepthStencilState(descriptor: descriptor) else {
            throw RenderError.unavailable("No translucent depth state.")
        }
        readDepth = passive
        var archive = try Workshop(shader.deletingLastPathComponent().appendingPathComponent("Workshop.enc"))
        let workshop = try archive.read()
        meshes = try Mesh.allCases.map { kind in
            let geometry = try Geometry(kind,workshop: workshop)
            guard let vertices = device.makeBuffer(bytes: geometry.vertices, length: geometry.vertices.count * MemoryLayout<Vertex>.stride),
                  let indices = device.makeBuffer(bytes: geometry.indices, length: geometry.indices.count * MemoryLayout<UInt16>.stride) else {
                throw RenderError.unavailable("Failed to upload \(kind).")
            }
            return BufferMesh(vertices: vertices, indices: indices, count: geometry.indices.count)
        }
        let length = MemoryLayout<Instance>.stride * capacity
        buffers = try (0..<3).map { _ in
            guard let buffer = device.makeBuffer(length: length, options: [.storageModeShared, .cpuCacheModeWriteCombined]) else {
                throw RenderError.unavailable("No memory for instances.")
            }
            return buffer
        }
    }

    func target(width: Int, height: Int) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let result = device.makeTexture(descriptor: descriptor) else { throw RenderError.unavailable("Cannot create film frame.") }
        return result
    }

    @discardableResult
    func render(_ scene: SetBuilder, lens: Lens, lighting: Lighting, into destination: MTLTexture,
                drawable: CAMetalDrawable? = nil, finished: (@Sendable (Double) -> Void)? = nil) throws -> Bool {
        let width = destination.width
        let height = destination.height
        if targets?.color.width != width || targets?.color.height != height {
            targets = try Targets(device, width: width, height: height, samples: samples, shadowSize: width < 750 ? 1024 : 2048)
        }
        guard let targets, let commands = queue.makeCommandBuffer() else { throw RenderError.unavailable("Lost render context.") }
        if slots.wait(timeout: drawable == nil ? .distantFuture : .now()) == .timedOut {
            missedFrames += 1
            return false
        }
        var committed = false
        defer { if !committed { slots.signal() } }
        let buffer = buffers[frameIndex % buffers.count]
        frameIndex += 1
        draws.removeAll(keepingCapacity: true)
        instances = 0
        for (index, batch) in scene.batches.enumerated() where !batch.isEmpty {
            guard instances + batch.count <= capacity else { throw RenderError.unavailable("Stage instance capacity exceeded.") }
            let start = instances * MemoryLayout<Instance>.stride
            batch.withUnsafeBytes { bytes in
                if let address = bytes.baseAddress { buffer.contents().advanced(by: start).copyMemory(from: address, byteCount: bytes.count) }
            }
            draws.append((index, start, batch.count))
            instances += batch.count
        }
        let aspect = Float(width) / Float(height)
        let camera = lens.matrix(aspect: aspect)
        let sun = normalize(Vec(-3.3,6.0,3.2))
        var uniforms = Uniforms(camera: camera, light: lightMatrix(sun), inverse: camera.inverse,
                                eye: Quad(lens.eye, distance(lens.eye,lens.target)), sun: Quad(sun,lens.fov),
                                show: Quad(lighting.time,lighting.arena,lighting.build,lighting.beat),
                                feel: Quad(lighting.pulse,lighting.stars,lighting.gentle,lighting.motif),
                                display: Quad(Float(width),Float(height),lighting.transparent ? 1 : 0,lighting.exposure),
                                rhythm: lighting.rhythm,concert: lighting.concert,timbre: lighting.timbre)
        let uniformSize = MemoryLayout<Uniforms>.stride
        func encode(_ pass: MTLRenderPassDescriptor, _ state: MTLRenderPipelineState) throws -> MTLRenderCommandEncoder {
            guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { throw RenderError.unavailable("Failed to encode frame.") }
            encoder.setRenderPipelineState(state)
            return encoder
        }
        func draw(_ encoder: MTLRenderCommandEncoder, cast: Bool = false) {
            encoder.setVertexBytes(&uniforms,length: uniformSize,index: 2)
            encoder.setDepthStencilState(depth)
            encoder.setFrontFacing(.counterClockwise)
            encoder.setCullMode(.back)
            for batch in draws {
                if batch.index >= Mesh.ticket.rawValue {
                    if cast { break }
                    encoder.setCullMode(.none)
                    if batch.index == Mesh.ticket.rawValue { encoder.setRenderPipelineState(crowd) }
                    else {
                        encoder.setRenderPipelineState(batch.index == Mesh.beam.rawValue ? shafts : twinkle)
                        encoder.setDepthStencilState(readDepth)
                    }
                }
                let mesh = meshes[batch.index]
                encoder.setVertexBuffer(mesh.vertices,offset: 0,index: 0)
                encoder.setVertexBuffer(buffer,offset: batch.start,index: 1)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint16,
                                              indexBuffer: mesh.indices,indexBufferOffset: 0,instanceCount: batch.count)
            }
            encoder.endEncoding()
        }
        let shadowPass = MTLRenderPassDescriptor()
        shadowPass.depthAttachment.texture = targets.shade
        shadowPass.depthAttachment.loadAction = .clear
        shadowPass.depthAttachment.clearDepth = 1
        shadowPass.depthAttachment.storeAction = .store
        let caster = try encode(shadowPass,shadow)
        caster.setDepthBias(0.00015,slopeScale: 1.25,clamp: 0.0025)
        draw(caster,cast: true)

        let stage = MTLRenderPassDescriptor()
        stage.colorAttachments[0].texture = targets.multisample ?? targets.color
        stage.colorAttachments[0].loadAction = .clear
        stage.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,0)
        stage.colorAttachments[0].resolveTexture = targets.multisample == nil ? nil : targets.color
        stage.colorAttachments[0].storeAction = targets.multisample == nil ? .store : .multisampleResolve
        stage.depthAttachment.texture = targets.depth
        stage.depthAttachment.loadAction = .clear
        stage.depthAttachment.clearDepth = 1
        stage.depthAttachment.storeAction = .dontCare
        let painter = try encode(stage,base)
        painter.setFragmentBytes(&uniforms,length: uniformSize,index: 0)
        painter.setFragmentTexture(targets.shade,index: 0)
        draw(painter)

        func post(_ state: MTLRenderPipelineState, _ source: MTLTexture, _ target: MTLTexture,
                  _ second: MTLTexture? = nil) throws {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = target
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            let encoder = try encode(pass,state)
            encoder.setFragmentBytes(&uniforms,length: uniformSize,index: 0)
            encoder.setFragmentTexture(source,index: 0)
            if let second { encoder.setFragmentTexture(second,index: 1) }
            encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
            encoder.endEncoding()
        }
        try post(highlight,targets.color,targets.blurA)
        try post(soften,targets.blurA,targets.blurB)
        try post(composite,targets.color,destination,targets.blurB)
        if let drawable { commands.present(drawable) }
        commands.addCompletedHandler { [slots] result in
            slots.signal()
            finished?((result.gpuEndTime - result.gpuStartTime) * 1000)
        }
        commands.commit()
        committed = true
        if drawable == nil {
            commands.waitUntilCompleted()
            if let error = commands.error { throw error }
        }
        return true
    }
}

func packedFrame(_ texture: MTLTexture) -> Data {
    let stride = texture.width * 4
    var data = Data(count: stride * texture.height)
    data.withUnsafeMutableBytes { bytes in
        if let base = bytes.baseAddress {
            texture.getBytes(base, bytesPerRow: stride, from: MTLRegionMake2D(0,0,texture.width,texture.height), mipmapLevel: 0)
        }
    }
    return data
}

func imageFromTexture(_ texture: MTLTexture) throws -> CGImage {
    let stride = texture.width * 4
    let data = packedFrame(texture)
    let info = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
    guard let provider = CGDataProvider(data: data as CFData),
          let image = CGImage(width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: stride, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
        throw RenderError.unavailable("Could not read film frame.")
    }
    return image
}

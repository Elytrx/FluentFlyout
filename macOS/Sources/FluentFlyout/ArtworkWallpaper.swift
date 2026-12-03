import AppKit
import ImageIO
import MetalKit
import SwiftUI
import os

enum WallpaperArtwork: String, CaseIterable {
    case grainOrbs = "grain-orbs"
    case cloudRibbons = "cloud-ribbons"
    case thermalFlow = "thermal-flow"
    case sunlitMeadow = "sunlit-meadow"
    case forestCitadel = "forest-citadel"
    case starlitCauseway = "starlit-causeway"
    case neonMesh = "neon-mesh"
    case liquidChrome = "liquid-chrome"
    case prismFolds = "prism-folds"
    case glassMeadow = "glass-meadow"
    case glassStars = "glass-stars"

    var isAnimated: Bool { self == .neonMesh || !motionRegions.isEmpty }

    func url(in directory: URL) -> URL {
        directory.appendingPathComponent("Widescreen", isDirectory: true).appendingPathComponent("\(rawValue).png")
    }

    var thumbnail: NSImage? { WallpaperAssets.thumbnail(for: self) }
}

private enum WallpaperAssets {
    static let directory: URL? = {
        if let resources = Bundle.main.url(forResource: "Flow_Flow", withExtension: "bundle"),
           let bundle = Bundle(url: resources) {
            return bundle.url(forResource: "Wallpapers", withExtension: nil)
        }
        #if SWIFT_PACKAGE
        return Bundle.module.url(forResource: "Wallpapers", withExtension: nil)
        #else
        return nil
        #endif
    }()

    private static let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 4
        return cache
    }()
    private static let thumbnails = NSCache<NSString, NSImage>()

    static func thumbnail(for artwork: WallpaperArtwork) -> NSImage? {
        let key = artwork.rawValue as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let directory, let source = CGImageSourceCreateWithURL(artwork.url(in: directory) as CFURL, nil)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 420
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        thumbnails.setObject(image, forKey: key)
        return image
    }

    static func image(for artwork: WallpaperArtwork) -> NSImage? {
        let key = artwork.rawValue as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let directory, let image = NSImage(contentsOf: artwork.url(in: directory)) else { return nil }
        images.setObject(image, forKey: key)
        return image
    }
}

struct ArtworkWallpaper: View {
    let artwork: WallpaperArtwork
    let phase: Double
    let movement: Double
    let primary: Color?
    let secondary: Color?

    var body: some View {
        if let renderer = ArtworkRenderer.shared, let texture = renderer.texture(for: artwork) {
            MetalArtworkWallpaper(renderer: renderer, texture: texture,
                                  frame: ArtworkFrame(artwork: artwork, phase: phase, movement: movement,
                                                      primary: primary, secondary: secondary))
        } else if let image = WallpaperAssets.image(for: artwork) {
            GeometryReader { geometry in
                let size = geometry.size
                let scale = artwork == .neonMesh ? 1.02 + 0.018 * sin(phase * 2) + abs(movement) * 0.015 : 1
                let drift = artwork == .neonMesh ? sin(phase) * size.width * 0.016 : 0
                ZStack {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(scale)
                        .offset(x: drift)
                    if let tint = primary ?? secondary {
                        LinearGradient(colors: [tint, secondary ?? tint], startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                            .blendMode(.color)
                            .opacity(0.62)
                    }
                }
                .compositingGroup()
                .clipped()
            }
        } else {
            Color.black
        }
    }
}

struct ArtworkFrame: Equatable {
    fileprivate let uniforms: ArtworkUniforms
    fileprivate let warps: [ArtworkWarp]

    init(artwork: WallpaperArtwork, phase: Double, movement: Double, primary: Color?, secondary: Color?) {
        let mesh = artwork == .neonMesh
        let phase = Float(phase.truncatingRemainder(dividingBy: 2 * .pi))
        let strength = 1 + Float(min(2, max(-1.65, movement))) * 0.22
        let warps = artwork.motionRegions.map { $0.warp(phase: phase, strength: strength) }
        self.warps = warps
        uniforms = ArtworkUniforms(primary: Self.components(primary), secondary: Self.components(secondary),
                                   phase: mesh ? phase : 0, movement: mesh ? Float(movement) : 0,
                                   mesh: mesh ? 1 : 0, warpCount: UInt32(warps.count))
    }

    private static func components(_ color: Color?) -> SIMD4<Float> {
        guard let color, let rgb = NSColor(color).usingColorSpace(.sRGB) else { return .zero }
        return SIMD4(Float(rgb.redComponent), Float(rgb.greenComponent), Float(rgb.blueComponent), 1)
    }
}

// Keep the field order aligned with ArtworkUniforms in ArtworkMotion.metal.
fileprivate struct ArtworkUniforms: Equatable {
    let primary: SIMD4<Float>
    let secondary: SIMD4<Float>
    var viewport: SIMD2<Float> = .zero
    let phase: Float
    let movement: Float
    let mesh: UInt32
    let warpCount: UInt32
}

final class ArtworkRenderer {
    static let shared = WallpaperAssets.directory.flatMap { ArtworkRenderer(directory: $0) }
    static let pixelFormat: MTLPixelFormat = .bgra8Unorm
    private static let logger = Logger(subsystem: "io.github.elytrx.fluentflyout", category: "wallpaper")

    let device: MTLDevice
    private let directory: URL
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let textureLoader: MTKTextureLoader
    private let textures = NSCache<NSString, AnyObject>()

    init?(directory: URL) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        do {
            let source = try String(contentsOf: directory.appendingPathComponent("ArtworkMotion.metal"), encoding: .utf8)
            let library = try device.makeLibrary(source: source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "Artwork Wallpaper"
            descriptor.vertexFunction = library.makeFunction(name: "wallpaperVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "wallpaperFragment")
            descriptor.colorAttachments[0].pixelFormat = Self.pixelFormat
            self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            Self.logger.error("Could not prepare artwork animation: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        self.directory = directory
        self.device = device
        self.queue = queue
        self.textureLoader = MTKTextureLoader(device: device)
        textures.countLimit = 4
    }

    func texture(for artwork: WallpaperArtwork) -> MTLTexture? {
        let key = artwork.rawValue as NSString
        if let cached = textures.object(forKey: key) as? MTLTexture { return cached }
        do {
            let texture = try textureLoader.newTexture(URL: artwork.url(in: directory), options: [
                .origin: MTKTextureLoader.Origin.topLeft, .SRGB: false, .generateMipmaps: true
            ])
            textures.setObject(texture, forKey: key)
            return texture
        } catch {
            Self.logger.error("Could not load wallpaper \(artwork.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func makeFrame(_ frame: ArtworkFrame, texture: MTLTexture, pass: MTLRenderPassDescriptor) -> MTLCommandBuffer? {
        guard let target = pass.colorAttachments[0].texture, let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var parameters = frame.uniforms
        parameters.viewport = SIMD2(Float(target.width), Float(target.height))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&parameters, length: MemoryLayout<ArtworkUniforms>.stride, index: 0)
        let warps = frame.warps.isEmpty ? [ArtworkWarp.empty] : frame.warps
        warps.withUnsafeBufferPointer { buffer in
            encoder.setFragmentBytes(buffer.baseAddress!, length: buffer.count * MemoryLayout<ArtworkWarp>.stride, index: 1)
        }
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return buffer
    }
}

private struct MetalArtworkWallpaper: NSViewRepresentable {
    let renderer: ArtworkRenderer
    let texture: MTLTexture
    let frame: ArtworkFrame

    func makeCoordinator() -> Coordinator {
        Coordinator(renderer: renderer, texture: texture, frame: frame)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = ArtworkRenderer.pixelFormat
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.delegate = context.coordinator
        view.needsDisplay = true
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        guard context.coordinator.frame != frame || context.coordinator.texture !== texture else { return }
        context.coordinator.frame = frame
        context.coordinator.texture = texture
        view.needsDisplay = true
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let renderer: ArtworkRenderer
        var texture: MTLTexture
        var frame: ArtworkFrame

        init(renderer: ArtworkRenderer, texture: MTLTexture, frame: ArtworkFrame) {
            self.renderer = renderer
            self.texture = texture
            self.frame = frame
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            view.needsDisplay = true
        }

        func draw(in view: MTKView) {
            guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let buffer = renderer.makeFrame(frame, texture: texture, pass: pass) else { return }
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

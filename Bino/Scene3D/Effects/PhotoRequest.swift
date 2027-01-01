import CoreGraphics
import Foundation
import Metal
import os

// One picture of the finished frame, drawn once more into a texture that the processor can read.
final class PhotoRequest: @unchecked Sendable {
    private let waiting = OSAllocatedUnfairLock<(@Sendable (CGImage?) -> Void)?>(initialState: nil)

    func ask(_ answer: @escaping @Sendable (CGImage?) -> Void) {
        let old = waiting.withLock { value in
            defer { value = answer }
            return value
        }
        old?(nil)
    }

    func take() -> (@Sendable (CGImage?) -> Void)? {
        waiting.withLock { value in
            defer { value = nil }
            return value
        }
    }

    static func texture(like source: any MTLTexture, device: any MTLDevice) -> (any MTLTexture)? {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: source.width, height: source.height, mipmapped: false)
        shape.usage = [.renderTarget, .shaderRead]
        shape.storageMode = .shared
        return device.makeTexture(descriptor: shape)
    }

    static func image(_ texture: any MTLTexture) -> CGImage? {
        let row = texture.width * 4
        var bytes = Data(count: row * texture.height)
        bytes.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0) }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let source = CGDataProvider(data: bytes as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(
            width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space,
            bitmapInfo: info, provider: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

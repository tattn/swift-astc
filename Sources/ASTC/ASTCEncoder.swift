import CASTC

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// Encodes 8-bit RGBA images into ASTC (LDR, 2D) on the CPU, using every core for each image.
///
/// An encoder keeps its block size, color space and quality, and is reused for any number of images. It encodes one
/// image at a time: use separate encoders to encode in parallel.
public final class ASTCEncoder {
    /// How the encoder measures the error of the color channels.
    public enum ColorSpace: Sendable {
        /// Colors in sRGB, for a texture with an sRGB ASTC format such as `astc_4x4_srgb`.
        case sRGB
        /// Values that are not sRGB-encoded colors, such as normal maps and masks, for a texture with a linear
        /// ASTC format such as `astc_4x4_ldr`.
        case linear
    }

    /// How hard the encoder searches for a better block. Each step up takes several times longer.
    public enum Quality: Sendable {
        case fastest
        case fast
        case medium
        case thorough
        case veryThorough
        case exhaustive

        var value: Float {
            switch self {
            case .fastest: 0
            case .fast: 10
            case .medium: 60
            case .thorough: 98
            case .veryThorough: 99
            case .exhaustive: 100
            }
        }
    }

    public let blockSize: ASTCBlockSize
    public let colorSpace: ColorSpace
    private let encoder: OpaquePointer

    /// - Parameter threadCount: The threads that share each image. `nil` uses one for each active core.
    public init(
        blockSize: ASTCBlockSize = .size4x4,
        colorSpace: ColorSpace,
        quality: Quality = .medium,
        threadCount: Int? = nil
    ) throws(ASTCError) {
        let threadCount = threadCount ?? ProcessInfo.processInfo.activeProcessorCount
        precondition(threadCount > 0, "threadCount must be positive")
        var encoder: OpaquePointer?
        let result = castc_encoder_create(
            UInt32(blockSize.width),
            UInt32(blockSize.height),
            colorSpace == .sRGB ? 1 : 0,
            quality.value,
            UInt32(threadCount),
            &encoder
        )
        guard result == 0, let encoder else { throw ASTCError(code: result) }
        self.blockSize = blockSize
        self.colorSpace = colorSpace
        self.encoder = encoder
    }

    deinit {
        castc_encoder_destroy(encoder)
    }

    /// Encodes an image of top-to-bottom rows of RGBA pixels, one byte per channel, with straight (not premultiplied)
    /// alpha.
    ///
    /// - Parameter mipmapped: Whether to also make and encode every mip level down to 1×1. Each level halves the one
    ///   above it by averaging 2×2 pixels, in linear light for `ColorSpace.sRGB` as a GPU filters an sRGB texture.
    public func encode(rgba pixels: [UInt8], width: Int, height: Int, mipmapped: Bool = false) throws(ASTCError)
        -> ASTCImage
    {
        precondition(width > 0 && height > 0, "The image must not be empty")
        precondition(pixels.count == width * height * 4, "pixels must hold width × height RGBA pixels")
        var levels = [try encodeLevel(pixels, width: width, height: height)]
        guard mipmapped else {
            return ASTCImage(blockSize: blockSize, width: width, height: height, levels: levels)
        }
        var pixels = pixels
        var size = (width: width, height: height)
        while size.width > 1 || size.height > 1 {
            let next = (width: max(size.width / 2, 1), height: max(size.height / 2, 1))
            var smaller = [UInt8](repeating: 0, count: next.width * next.height * 4)
            smaller.withUnsafeMutableBufferPointer { output in
                castc_downsample(
                    pixels,
                    UInt32(size.width),
                    UInt32(size.height),
                    colorSpace == .sRGB ? 1 : 0,
                    output.baseAddress
                )
            }
            pixels = smaller
            size = next
            levels.append(try encodeLevel(pixels, width: size.width, height: size.height))
        }
        return ASTCImage(blockSize: blockSize, width: width, height: height, levels: levels)
    }

    private func encodeLevel(_ pixels: [UInt8], width: Int, height: Int) throws(ASTCError) -> [UInt8] {
        var encoded = [UInt8](repeating: 0, count: blockSize.byteCount(width: width, height: height))
        let result = encoded.withUnsafeMutableBufferPointer { output in
            castc_encoder_compress(encoder, pixels, UInt32(width), UInt32(height), output.baseAddress, output.count)
        }
        guard result == 0 else { throw ASTCError(code: result) }
        return encoded
    }
}

/// A failure that the underlying encoder reports, such as running out of memory.
public struct ASTCError: Error, CustomStringConvertible {
    public let description: String

    init(code: Int32) {
        description = castc_error_string(code).map { String(cString: $0) } ?? "Unknown error \(code)"
    }
}

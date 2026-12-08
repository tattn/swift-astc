#if canImport(Metal)
import ASTC
import Foundation
import Metal
import Testing

/// Decodes what the encoder wrote on the GPU, the reader the images are made for.
@Suite(.enabled(if: GPUDecoder.isAvailable, "Needs a GPU that reads ASTC"))
struct GPUDecodeTests {
    @Test(arguments: [ASTCBlockSize.size4x4, .size6x6, .size8x8, .size12x12])
    func decodedImageIsCloseToTheSource(blockSize: ASTCBlockSize) throws {
        let (width, height) = (96, 80)
        let pixels = TestImage.gradient(width: width, height: height)
        let image = try ASTCEncoder(blockSize: blockSize, colorSpace: .linear, quality: .medium)
            .encode(rgba: pixels, width: width, height: height)
        let decoded = try GPUDecoder().decode(image, colorSpace: .linear, level: 0)
        let squaredError = zip(pixels, decoded).reduce(0.0) { sum, pair in
            let difference = Double(pair.0) - Double(pair.1 * 255)
            return sum + difference * difference
        }
        let psnr = 10 * log10(255 * 255 / (squaredError / Double(pixels.count)))
        // About 2 dB under what the encoder reaches, so that a real loss of quality fails.
        let minimum: [ASTCBlockSize: Double] = [.size4x4: 45, .size6x6: 38, .size8x8: 35, .size12x12: 24]
        #expect(psnr > minimum[blockSize]!, "PSNR \(psnr) dB")
    }

    @Test func sRGBImageDecodesToTheSourceColors() throws {
        let pixels = [UInt8]([200, 120, 40, 255]).repeated(16)
        let image = try ASTCEncoder(colorSpace: .sRGB).encode(rgba: pixels, width: 4, height: 4)
        let decoded = try GPUDecoder().decode(image, colorSpace: .sRGB, level: 0)
        for (source, value) in zip(pixels, decoded).prefix(4) {
            #expect(abs(Self.sRGB(fromLinear: value) - Double(source)) < 1, "\(source) decoded as \(value)")
        }
    }

    @Test func sRGBLevelsAverageInLinearLight() throws {
        // Black and white columns: half the light, which is 188 in sRGB rather than 128.
        let pixels = [UInt8]([0, 0, 0, 255, 255, 255, 255, 255]).repeated(2)
        let image = try ASTCEncoder(colorSpace: .sRGB).encode(rgba: pixels, width: 2, height: 2, mipmapped: true)
        let decoded = try GPUDecoder().decode(image, colorSpace: .sRGB, level: 1)
        #expect(abs(decoded[0] - 0.5) < 0.01)
        #expect(abs(decoded[3] - 1) < 0.01)
    }

    @Test func linearLevelsAverageTheValues() throws {
        let pixels = [UInt8]([0, 0, 0, 0, 255, 255, 255, 255]).repeated(2)
        let image = try ASTCEncoder(colorSpace: .linear).encode(rgba: pixels, width: 2, height: 2, mipmapped: true)
        let decoded = try GPUDecoder().decode(image, colorSpace: .linear, level: 1)
        for value in decoded.prefix(4) {
            #expect(abs(value * 255 - 128) < 1)
        }
    }

    private static func sRGB(fromLinear value: Float) -> Double {
        let linear = Double(value)
        let encoded = linear <= 0.0031308 ? linear * 12.92 : 1.055 * pow(linear, 1 / 2.4) - 0.055
        return encoded * 255
    }
}

struct GPUDecoder {
    static var isAvailable: Bool {
        MTLCreateSystemDefaultDevice()?.supportsFamily(.apple2) ?? false
    }

    private static let source = """
        #include <metal_stdlib>
        using namespace metal;

        kernel void decode(texture2d<float> image [[texture(0)]], device float4 *pixels [[buffer(0)]],
                           constant uint &mip [[buffer(1)]], uint2 position [[thread_position_in_grid]]) {
            uint width = image.get_width(mip);
            uint height = image.get_height(mip);
            if (position.x >= width || position.y >= height) {
                return;
            }
            constexpr sampler nearest(filter::nearest, mip_filter::nearest);
            float2 coordinate = (float2(position) + 0.5) / float2(width, height);
            pixels[position.y * width + position.x] = image.sample(nearest, coordinate, level(float(mip)));
        }
        """

    private let device: any MTLDevice
    private let pipeline: any MTLComputePipelineState

    init() throws {
        device = try #require(MTLCreateSystemDefaultDevice())
        let library = try device.makeLibrary(source: Self.source, options: nil)
        pipeline = try device.makeComputePipelineState(function: try #require(library.makeFunction(name: "decode")))
    }

    /// The decoded RGBA values of a level, 0 to 1, in linear light for `ASTCEncoder.ColorSpace.sRGB`.
    func decode(_ image: ASTCImage, colorSpace: ASTCEncoder.ColorSpace, level: Int) throws -> [Float] {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat(image.blockSize, colorSpace),
            width: image.width,
            height: image.height,
            mipmapped: true
        )
        descriptor.mipmapLevelCount = image.levels.count
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        for (index, bytes) in image.levels.enumerated() {
            let size = image.size(ofLevel: index)
            texture.replace(
                region: MTLRegionMake2D(0, 0, size.width, size.height),
                mipmapLevel: index,
                withBytes: bytes,
                bytesPerRow: image.bytesPerRow(ofLevel: index)
            )
        }
        let size = image.size(ofLevel: level)
        let output = try #require(device.makeBuffer(length: size.width * size.height * 16, options: .storageModeShared))
        let commandBuffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        let encoder = try #require(commandBuffer.makeComputeCommandEncoder())
        var mip = UInt32(level)
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBuffer(output, offset: 0, index: 0)
        encoder.setBytes(&mip, length: MemoryLayout<UInt32>.size, index: 1)
        encoder.dispatchThreads(
            MTLSize(width: size.width, height: size.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        let values = output.contents().bindMemory(to: Float.self, capacity: size.width * size.height * 4)
        return Array(UnsafeBufferPointer(start: values, count: size.width * size.height * 4))
    }

    private static func pixelFormat(_ blockSize: ASTCBlockSize, _ colorSpace: ASTCEncoder.ColorSpace) -> MTLPixelFormat {
        let formats: [ASTCBlockSize: (sRGB: MTLPixelFormat, linear: MTLPixelFormat)] = [
            .size4x4: (.astc_4x4_srgb, .astc_4x4_ldr),
            .size5x4: (.astc_5x4_srgb, .astc_5x4_ldr),
            .size5x5: (.astc_5x5_srgb, .astc_5x5_ldr),
            .size6x5: (.astc_6x5_srgb, .astc_6x5_ldr),
            .size6x6: (.astc_6x6_srgb, .astc_6x6_ldr),
            .size8x5: (.astc_8x5_srgb, .astc_8x5_ldr),
            .size8x6: (.astc_8x6_srgb, .astc_8x6_ldr),
            .size8x8: (.astc_8x8_srgb, .astc_8x8_ldr),
            .size10x5: (.astc_10x5_srgb, .astc_10x5_ldr),
            .size10x6: (.astc_10x6_srgb, .astc_10x6_ldr),
            .size10x8: (.astc_10x8_srgb, .astc_10x8_ldr),
            .size10x10: (.astc_10x10_srgb, .astc_10x10_ldr),
            .size12x10: (.astc_12x10_srgb, .astc_12x10_ldr),
            .size12x12: (.astc_12x12_srgb, .astc_12x12_ldr),
        ]
        let format = formats[blockSize]!
        return colorSpace == .sRGB ? format.sRGB : format.linear
    }
}

extension Array {
    fileprivate func repeated(_ count: Int) -> [Element] {
        Array(repeatElement(self, count: count).joined())
    }
}
#endif

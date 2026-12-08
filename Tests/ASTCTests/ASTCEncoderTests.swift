import ASTC
import Testing

@Suite
struct ASTCEncoderTests {
    @Test func blocksCoverPartialEdges() {
        #expect(ASTCBlockSize.size4x4.bytesPerRow(width: 5) == 32)
        #expect(ASTCBlockSize.size4x4.byteCount(width: 5, height: 5) == 64)
        #expect(ASTCBlockSize.size6x6.byteCount(width: 13, height: 7) == 96)
        #expect(ASTCBlockSize.size12x12.byteCount(width: 1, height: 1) == 16)
    }

    @Test func mipmappedImageHasEveryLevelDownToOnePixel() throws {
        let encoder = try ASTCEncoder(colorSpace: .linear, quality: .fastest)
        let image = try encoder.encode(rgba: TestImage.gradient(width: 10, height: 3), width: 10, height: 3, mipmapped: true)
        #expect(image.levels.count == 4)
        #expect((0..<4).map { image.size(ofLevel: $0).width } == [10, 5, 2, 1])
        #expect((0..<4).map { image.size(ofLevel: $0).height } == [3, 1, 1, 1])
        #expect(image.levels.map(\.count) == [48, 32, 16, 16])
        #expect(image.isWellFormed)
    }

    @Test func imageWithoutMipmapsHasOneLevel() throws {
        let encoder = try ASTCEncoder(blockSize: .size8x8, colorSpace: .sRGB, quality: .fastest)
        let image = try encoder.encode(rgba: TestImage.gradient(width: 20, height: 9), width: 20, height: 9)
        #expect(image.levels.map(\.count) == [96])
        #expect(image.byteCount == 96)
        #expect(image.isWellFormed)
    }

    @Test func malformedImagesAreRejected() {
        let block = [UInt8](repeating: 0, count: 16)
        #expect(ASTCImage(blockSize: .size4x4, width: 4, height: 4, levels: [block, block, block]).isWellFormed)
        #expect(!ASTCImage(blockSize: .size4x4, width: 4, height: 4, levels: [block, block, block, block]).isWellFormed)
        #expect(!ASTCImage(blockSize: .size4x4, width: 8, height: 4, levels: [block]).isWellFormed)
        #expect(!ASTCImage(blockSize: .size4x4, width: 4, height: 4, levels: []).isWellFormed)
    }

    @Test func sameInputEncodesTheSame() throws {
        let pixels = TestImage.gradient(width: 64, height: 64)
        let first = try ASTCEncoder(colorSpace: .sRGB, quality: .fast).encode(rgba: pixels, width: 64, height: 64)
        let second = try ASTCEncoder(colorSpace: .sRGB, quality: .fast, threadCount: 1)
            .encode(rgba: pixels, width: 64, height: 64)
        #expect(first == second)
    }
}

enum TestImage {
    /// Smooth color ramps with an alpha checkerboard, so that both smooth areas and hard edges are encoded.
    static func gradient(width: Int, height: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let index = (y * width + x) * 4
                pixels[index] = UInt8(x * 255 / max(width - 1, 1))
                pixels[index + 1] = UInt8(y * 255 / max(height - 1, 1))
                pixels[index + 2] = UInt8((x + y) * 255 / max(width + height - 2, 1))
                pixels[index + 3] = (x / 8 + y / 8).isMultiple(of: 2) ? 255 : 0
            }
        }
        return pixels
    }
}

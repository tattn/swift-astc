/// The footprint in pixels that one 16-byte ASTC block covers. Larger blocks take fewer bits per pixel and lose more
/// detail: 8 bits per pixel at 4×4, 0.89 at 12×12.
public struct ASTCBlockSize: Hashable, Sendable, CaseIterable, CustomStringConvertible {
    public let width: Int
    public let height: Int

    private init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
    }

    public static let size4x4 = ASTCBlockSize(4, 4)
    public static let size5x4 = ASTCBlockSize(5, 4)
    public static let size5x5 = ASTCBlockSize(5, 5)
    public static let size6x5 = ASTCBlockSize(6, 5)
    public static let size6x6 = ASTCBlockSize(6, 6)
    public static let size8x5 = ASTCBlockSize(8, 5)
    public static let size8x6 = ASTCBlockSize(8, 6)
    public static let size8x8 = ASTCBlockSize(8, 8)
    public static let size10x5 = ASTCBlockSize(10, 5)
    public static let size10x6 = ASTCBlockSize(10, 6)
    public static let size10x8 = ASTCBlockSize(10, 8)
    public static let size10x10 = ASTCBlockSize(10, 10)
    public static let size12x10 = ASTCBlockSize(12, 10)
    public static let size12x12 = ASTCBlockSize(12, 12)

    public static let allCases: [ASTCBlockSize] = [
        .size4x4, .size5x4, .size5x5, .size6x5, .size6x6, .size8x5, .size8x6, .size8x8,
        .size10x5, .size10x6, .size10x8, .size10x10, .size12x10, .size12x12,
    ]

    /// The bytes of one row of blocks in an image `width` pixels wide, as a GPU texture upload takes it.
    public func bytesPerRow(width: Int) -> Int {
        (width + self.width - 1) / self.width * 16
    }

    /// The bytes of an image of `width` × `height` pixels.
    public func byteCount(width: Int, height: Int) -> Int {
        bytesPerRow(width: width) * ((height + self.height - 1) / self.height)
    }

    public var description: String {
        "\(width)x\(height)"
    }
}

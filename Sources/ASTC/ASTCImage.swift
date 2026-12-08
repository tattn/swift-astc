/// An ASTC-encoded image and its mip levels, ready to upload to a GPU texture of the matching ASTC format.
public struct ASTCImage: Hashable, Sendable {
    public let blockSize: ASTCBlockSize
    public let width: Int
    public let height: Int
    /// The encoded levels, the full-size image first. Each level holds its blocks row by row from the top.
    public let levels: [[UInt8]]

    public init(blockSize: ASTCBlockSize, width: Int, height: Int, levels: [[UInt8]]) {
        self.blockSize = blockSize
        self.width = width
        self.height = height
        self.levels = levels
    }

    /// The size in pixels of a mip level.
    public func size(ofLevel level: Int) -> (width: Int, height: Int) {
        (max(width >> level, 1), max(height >> level, 1))
    }

    /// The bytes of one row of blocks in a mip level.
    public func bytesPerRow(ofLevel level: Int) -> Int {
        blockSize.bytesPerRow(width: size(ofLevel: level).width)
    }

    /// The bytes of all the levels.
    public var byteCount: Int {
        levels.reduce(0) { $0 + $1.count }
    }

    /// Whether every level holds the bytes its size needs, and there are no levels past 1×1. Check this before
    /// uploading an image restored from storage: a GPU reads past the end of a level that is too short.
    public var isWellFormed: Bool {
        guard width > 0, height > 0, !levels.isEmpty, levels.count <= Self.levelCount(width: width, height: height)
        else { return false }
        return levels.indices.allSatisfy { level in
            let size = size(ofLevel: level)
            return levels[level].count == blockSize.byteCount(width: size.width, height: size.height)
        }
    }

    /// The number of mip levels down to 1×1.
    public static func levelCount(width: Int, height: Int) -> Int {
        Int.bitWidth - max(width, height).leadingZeroBitCount
    }
}

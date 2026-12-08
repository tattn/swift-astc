# swift-astc

Compress textures to ASTC at run time, from Swift.

ASTC textures take a quarter of the memory of RGBA8 or less, and GPUs read them directly. `ASTC` encodes the images your app loads, such as user-provided models and pictures, into ASTC for a GPU texture:

- Good quality, alpha included: the encoder is Arm's [astc-encoder](https://github.com/ARM-software/astc-encoder), the reference ASTC encoder
- Uses every core for each image
- Fast in Debug builds too, and adds nothing to your build time: the encoder comes prebuilt and optimized
- Makes mip levels as well, averaging sRGB colors in linear light as a GPU does
- Every block size from 4×4 (8 bits per pixel) to 12×12 (0.89 bits per pixel)

## Usage

```swift
.package(url: "https://github.com/tattn/swift-astc.git", from: "x.x.x")
```

```swift
.target(name: "MyTarget", dependencies: [.product(name: "ASTC", package: "swift-astc")])
```

```swift
import ASTC
import Metal

// `pixels` holds the RGBA bytes of the image, row by row from the top.
let encoder = try ASTCEncoder(blockSize: .size4x4, colorSpace: .sRGB, quality: .fast)
let image = try encoder.encode(rgba: pixels, width: width, height: height, mipmapped: true)

let descriptor = MTLTextureDescriptor.texture2DDescriptor(
    pixelFormat: .astc_4x4_srgb, width: image.width, height: image.height, mipmapped: true)
let texture = device.makeTexture(descriptor: descriptor)!
for (level, bytes) in image.levels.enumerated() {
    let size = image.size(ofLevel: level)
    texture.replace(
        region: MTLRegionMake2D(0, 0, size.width, size.height),
        mipmapLevel: level,
        withBytes: bytes,
        bytesPerRow: image.bytesPerRow(ofLevel: level))
}
```

Use `.linear` for images that do not hold sRGB colors, such as normal maps and masks, with a format such as `astc_4x4_ldr`. Encoding a large image takes a noticeable fraction of a second even with `.fast`, so keep the encoded `levels` if you load the same image again: `isWellFormed` checks an `ASTCImage` restored from storage before you upload it.

## Requirements

- Swift 6.2+
- iOS 15.0+ / macOS 12.0+, Android (arm64-v8a, x86_64)

## License

swift-astc is available under the MIT license. See the [LICENSE](./LICENSE) file for more info.

It includes astc-encoder 5.7.0, available under the Apache License 2.0. See [Native/astcenc/LICENSE.txt](./Native/astcenc/LICENSE.txt). An app that ships swift-astc ships astc-encoder, so include its license in your app's acknowledgements.

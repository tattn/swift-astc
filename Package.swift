// swift-tools-version: 6.2

import PackageDescription

/// The release whose prebuilt native library the package uses. The release workflow writes it.
let release = (
    version: "0.1.0",
    xcframeworkChecksum: "54b0a71fc6f9a8ff88333e216e673eeabdf3ae7bf92f6517e78756463348e168",
    artifactBundleChecksum: "bed26108154ec5cbefd1dbc826bdce534d564e17842cbe42970dc595d5fbd682"
)

/// With `SWIFT_ASTC_LOCAL_BINARIES` set, the package uses the native library that `scripts/build-binaries.sh` built
/// into `.build/binaries` instead of the released one.
let usesLocalBinaries = Context.environment["SWIFT_ASTC_LOCAL_BINARIES"] != nil

func nativeLibrary(_ name: String, artifact: String, checksum: String) -> Target {
    if usesLocalBinaries {
        return .binaryTarget(name: name, path: ".build/binaries/\(artifact)")
    }
    return .binaryTarget(
        name: name,
        url: "https://github.com/tattn/swift-astc/releases/download/\(release.version)/\(artifact).zip",
        checksum: checksum
    )
}

let package = Package(
    name: "swift-astc",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
    ],
    products: [
        .library(
            name: "ASTC",
            targets: ["ASTC"]
        ),
    ],
    targets: [
        .target(
            name: "ASTC",
            dependencies: [
                .target(name: "CASTCXCFramework", condition: .when(platforms: [.iOS, .macOS])),
                .target(name: "CASTCArtifactBundle", condition: .when(platforms: [.android])),
            ]
        ),
        nativeLibrary("CASTCXCFramework", artifact: "CASTC.xcframework", checksum: release.xcframeworkChecksum),
        nativeLibrary("CASTCArtifactBundle", artifact: "CASTC.artifactbundle", checksum: release.artifactBundleChecksum),
        .testTarget(
            name: "ASTCTests",
            dependencies: ["ASTC"]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where target.type != .binary {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("InternalImportsByDefault"),
        ]
}

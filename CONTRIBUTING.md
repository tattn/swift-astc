# Contributing to swift-astc

Thank you for your interest in swift-astc. This project is maintained by a single person with limited time for review. The rules below exist so that contributions can be reviewed and merged reliably within that time. Pull requests that do not follow them may be closed regardless of their content.

## What belongs in this package

This package encodes images into ASTC textures at run time. It is not a general texture tool:

- Encoding of 8-bit LDR images into 2D ASTC blocks, and what a texture upload needs around it (mip levels, sizes)
- Not decoding, HDR or 3D blocks, other texture formats, or image file reading and writing
- `Native/astcenc` holds the library part of astc-encoder's `Source` directory (every file not starting with `astcenccli_`) as it is released, without changes. The maintainer updates it to new astc-encoder releases

## Discuss large changes in an issue first

Unless your change is a bug fix or a typo fix in the documentation, open an issue and agree on the approach before writing a pull request. The following always require prior discussion:

- Changes to the public API
- Support for a new platform or architecture
- Changes to dependencies, supported OS versions, or the Swift version
- Changes to the directory layout, the build scripts, or the workflows

## One pull request, one purpose

- Solve exactly one problem per pull request. Put "while I was at it" changes in separate pull requests
- Keep the change under 300 lines as a guideline, and under 500 lines at most. If it has to be larger, propose how to split it in an issue first
- Keep refactoring separate from additions

## Checklist before opening a pull request

- [ ] The description links the related issue (for example `Closes #123`)
- [ ] The change has a single, focused purpose
- [ ] The branch is rebased on the latest `main`
- [ ] Tests in `Tests/ASTCTests` cover the change
- [ ] The native library builds with `scripts/build-binaries.sh`, and the tests pass against it on a Mac with Apple silicon
- [ ] No new compiler warnings are introduced
- [ ] No unrelated files are included (`.gitignore`, formatting-only diffs, generated files, and so on)
- [ ] The README is updated if the public API changed

## Building and testing

The package uses a prebuilt native library, attached to each release. To work on the package, build the library from `Native/` and point the package at it:

```sh
ANDROID_NDK_HOME=/path/to/ndk scripts/build-binaries.sh
SWIFT_ASTC_LOCAL_BINARIES=1 swift test
```

`scripts/build-binaries.sh` needs Xcode and the Android NDK, and writes the library into `.build/binaries`. Set `SWIFT_ASTC_LOCAL_BINARIES` for anything that reads the package manifest, Xcode included (`SWIFT_ASTC_LOCAL_BINARIES=1 xed .`).

`GPUDecodeTests` decode the encoded images on the GPU and check them against the source, so they run only on Macs whose GPU reads ASTC (Apple silicon).

CI builds the library and runs the tests on macOS once the maintainer approves the workflow run. Pull requests with failing CI will not be reviewed.

## Code

- Match the style, naming, and comment density of the surrounding code
- Write comments only where they explain why something is done. Comments that describe what the code does, or what was changed, are not needed
- Do not leave commented-out code behind

## Changes made with AI tools

Using AI tools is not prohibited, but the following applies:

- Before submitting, read, understand, and verify every line of the change yourself. Do not submit changes you cannot explain
- Do not submit large AI-generated changes as they are. The size and scope limits above apply unchanged
- Claims such as "tested" or "verified" in the pull request description must describe what you actually did yourself
- If you used an AI tool, mention it in the pull request description or in a commit trailer. This is not required, but it helps the review

## Review

- Review can take time. Please refrain from posting reminders while waiting for a reply
- A change may be declined because it does not fit the direction of the project, or because its maintenance cost outweighs its benefit
- Pull requests that receive no reply or update for an extended period will be closed

## Releases

The maintainer runs the Release workflow from the Actions tab with a version. It builds and tests the native library, commits the version and the checksums of the library into `Package.swift` (`scripts/set-release.sh`), attaches the library to a draft release of that commit, and publishes it, which creates the version's tag. A run that fails leaves no tag, and can be run again with the same version.

## License

By contributing, you agree that your contribution is released under the project's [license](./LICENSE).

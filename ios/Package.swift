// swift-tools-version: 6.0
import PackageDescription

// The Xcode target compiles these same files, with no dependency downloads.
let package = Package(
    name: "LvPaiCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "LvPaiCore", path: "LvPai/Core"),
        .testTarget(name: "LvPaiTests", dependencies: ["LvPaiCore"], path: "Tests")
    ]
)

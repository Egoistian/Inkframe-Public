// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "InkframePublic",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "InkframePublic", path: "Sources/Inkframe"),
        .testTarget(name: "InkframeTests", dependencies: ["InkframePublic"])
    ]
)

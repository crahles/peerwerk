// swift-tools-version: 5.10
import PackageDescription

// The standalone editor and tests need only Apple's SDK. The VPN target lives in Xcode.
let package = Package(
    name: "Peerwerk",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Peerwerk", path: "Sources",
                          exclude: ["Shared/Localization"], swiftSettings: [.define("EDITOR_ONLY")]),
        .testTarget(name: "PeerwerkTests", dependencies: ["Peerwerk"], path: "Tests")
    ]
)

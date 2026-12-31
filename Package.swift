// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nimble",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "NimbleCore"),
        .executableTarget(name: "Nimble", dependencies: ["NimbleCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "NimbleCoreTests", dependencies: ["NimbleCore"]),
    ]
)

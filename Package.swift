// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lucy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LucyCore"),
        .executableTarget(name: "Lucy", dependencies: ["LucyCore"]),
        .testTarget(name: "LucyCoreTests", dependencies: ["LucyCore"], exclude: ["Fixtures"]),
    ],
    swiftLanguageModes: [.v5]
)

// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BezelLine",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "BezelLineCore", targets: ["BezelLineCore"]),
        .executable(name: "BezelLine", targets: ["BezelLine"])
    ],
    targets: [
        .target(
            name: "BezelLineCore",
            path: "Sources/BezelLineCore"
        ),
        .executableTarget(
            name: "BezelLine",
            dependencies: ["BezelLineCore"],
            path: "Sources/BezelLine"
        ),
        .testTarget(
            name: "BezelLineCoreTests",
            dependencies: ["BezelLineCore"],
            path: "Tests/BezelLineCoreTests"
        )
    ]
)

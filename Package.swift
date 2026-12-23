// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AGYTouchBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "AGYTouchBar", targets: ["AGYTouchBar"])
    ],
    targets: [
        .executableTarget(
            name: "AGYTouchBar",
            path: "Sources/AGYTouchBar",
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        )
    ]
)

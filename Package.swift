// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "PulseBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PulseBar", targets: ["PulseBar"])
    ],
    targets: [
        .target(
            name: "TouchBarBridge",
            path: "Sources/TouchBarBridge",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "PulseBar",
            dependencies: ["TouchBarBridge"],
            path: "Sources/PulseBar",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)

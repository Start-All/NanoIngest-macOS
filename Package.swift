// swift-tools-version: 5.9

import PackageDescription

// Infer Sendable for the capture-free key paths used by SwiftUI table sorting
// while keeping the package in Swift 5 language mode.
let tableSettings: [SwiftSetting] = [.enableUpcomingFeature("InferSendableFromCaptures")]

let package = Package(
    name: "NanoIngest",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "NanoIngestCore", targets: ["NanoIngestCore"]),
        .executable(name: "NanoIngest", targets: ["NanoIngestApp"]),
        .executable(name: "NanoIngestSelfTest", targets: ["NanoIngestSelfTest"])
    ],
    targets: [
        .target(
            name: "NanoIngestCore",
            linkerSettings: [
                .linkedFramework("CryptoKit")
            ]
        ),
        .executableTarget(
            name: "NanoIngestApp",
            dependencies: ["NanoIngestCore"],
            swiftSettings: tableSettings,
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("DiskArbitration"),
                .linkedFramework("Network"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "NanoIngestSelfTest",
            dependencies: ["NanoIngestCore"]
        ),
        .testTarget(
            name: "NanoIngestCoreTests",
            dependencies: ["NanoIngestCore"]
        ),
        .testTarget(
            name: "NanoIngestAppTests",
            dependencies: ["NanoIngestApp", "NanoIngestCore"],
            swiftSettings: tableSettings
        )
    ],
    swiftLanguageVersions: [.v5]
)

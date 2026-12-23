// swift-tools-version: 5.9

import PackageDescription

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
            dependencies: ["NanoIngestApp", "NanoIngestCore"]
        )
    ],
    swiftLanguageVersions: [.v5]
)

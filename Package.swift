// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Unfound",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "UnfoundCore",
            targets: ["UnfoundCore"]
        ),
        .executable(
            name: "Unfound",
            targets: ["Unfound"]
        )
    ],
    targets: [
        .target(
            name: "UnfoundCore",
            path: "Sources/UnfoundCore"
        ),
        .executableTarget(
            name: "Unfound",
            dependencies: ["UnfoundCore"],
            path: "Sources/Unfound",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "UnfoundCoreTests",
            dependencies: ["UnfoundCore"],
            path: "Tests/UnfoundCoreTests"
        )
    ]
)

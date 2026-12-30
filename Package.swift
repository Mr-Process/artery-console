// swift-tools-version: 6.0
// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import PackageDescription

let package = Package(
    name: "Artery",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ArteryCore", targets: ["ArteryCore"]),
        .library(name: "ArteryUI", targets: ["ArteryUI"]),
        .executable(name: "Artery", targets: ["Artery"]),
        .executable(name: "ArterySnapshot", targets: ["ArterySnapshot"]),
    ],
    targets: [
        .target(name: "ArteryCore"),
        .target(name: "ArteryUI", dependencies: ["ArteryCore"]),
        .executableTarget(name: "Artery", dependencies: ["ArteryUI"]),
        .executableTarget(name: "ArterySnapshot", dependencies: ["ArteryUI"]),
        .testTarget(
            name: "ArteryCoreTests",
            dependencies: ["ArteryCore"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "ArteryIntegrationTests",
            dependencies: ["ArteryUI", "ArteryCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)

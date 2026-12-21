// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "iRing",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(name: "iRing", targets: ["iRing"])
    ],
    targets: [
        .target(
            name: "iRing",
            path: "Sources/iRing"
        )
    ]
)

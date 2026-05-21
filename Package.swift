// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "LPDemo",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "LPDemo",
            targets: ["LPDemo"]
        ),
    ],
    targets: [
        .target(
            name: "LPDemo"
        ),
    ]
)

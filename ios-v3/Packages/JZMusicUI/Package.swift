// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicUI",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "JZUI", targets: ["JZUI"]),
        .library(name: "JZFeatures", targets: ["JZFeatures"]),
        .library(name: "JZNetwork", targets: ["JZNetwork"]),
        .library(name: "JZPlatform", targets: ["JZPlatform"]),
        .library(name: "JZAudio", targets: ["JZAudio"]),
    ],
    dependencies: [
        .package(path: "../JZCoreKit"),
    ],
    targets: [
        .target(name: "JZUI", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
        ]),
        .target(name: "JZFeatures", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
            "JZUI",
        ]),
        .target(name: "JZNetwork", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
        ]),
        .target(name: "JZPlatform", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
        ]),
        .target(name: "JZAudio", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
        ]),
    ],
    swiftLanguageModes: [.v5]
)

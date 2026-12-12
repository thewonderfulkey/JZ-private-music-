// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicAdapters",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "JZNetwork", targets: ["JZNetwork"]),
        .library(name: "JZPlatform", targets: ["JZPlatform"]),
        .library(name: "JZAudio", targets: ["JZAudio"]),
    ],
    dependencies: [
        .package(path: "../JZCoreKit"),
    ],
    targets: [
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

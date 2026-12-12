// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicUI",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "JZUI", targets: ["JZUI"]),
        .library(name: "JZFeatures", targets: ["JZFeatures"]),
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
    ],
    swiftLanguageModes: [.v5]
)

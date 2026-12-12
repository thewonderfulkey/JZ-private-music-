// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicUI",
    platforms: [.iOS(.v17)],
    swiftLanguageModes: [.v5],
    products: [
        .library(name: "JZUI", targets: ["JZUI"]),
        .library(name: "JZFeatures", targets: ["JZFeatures"]),
        .library(name: "JZNetwork", targets: ["JZNetwork"]),
        .library(name: "JZPlatform", targets: ["JZPlatform"]),
        .library(name: "JZAudio", targets: ["JZAudio"]),
    ],
    targets: [
        .target(name: "JZUI", dependencies: ["JZCore"]),
        .target(name: "JZFeatures", dependencies: ["JZCore", "JZDomain", "JZUI"]),
        .target(name: "JZNetwork", dependencies: ["JZCore", "JZDomain"]),
        .target(name: "JZPlatform", dependencies: ["JZCore", "JZDomain"]),
        .target(name: "JZAudio", dependencies: ["JZCore", "JZDomain"]),
    ]
)

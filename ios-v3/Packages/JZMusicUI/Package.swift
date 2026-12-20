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
        // 测试包（v2.5.1 build 2）：定义 `JZ_UI_TUNING` 才编译「UI 调参」入口与 ui-tuning.json 读写。
        // 正式包前移除两处 `.define("JZ_UI_TUNING")`（见 docs/dev/v3-UI-plan.md §3）。
        .target(name: "JZUI", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
        ], swiftSettings: [
            .define("JZ_UI_TUNING"),
        ]),
        .target(name: "JZFeatures", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
            "JZUI",
        ], swiftSettings: [
            .define("JZ_UI_TUNING"),
        ]),
    ],
    swiftLanguageModes: [.v5]
)

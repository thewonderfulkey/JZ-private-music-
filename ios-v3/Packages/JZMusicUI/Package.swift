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
        // 正式包（v2.5.2 build 4）：UI 调参开关已在正式包前移除（JZ_UI_TUNING 0 处 define）；
        // 调参入口/面板不编译，TuningStore 运行时不读写 ui-tuning.json（见 docs/dev/v3-UI-plan.md §3）。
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

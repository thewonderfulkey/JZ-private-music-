// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PerfBench",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../ios-v3/Packages/JZCoreKit")],
    targets: [
        .executableTarget(name: "PerfBench",
                          dependencies: [.product(name: "JZCore", package: "JZCoreKit")])
    ]
)

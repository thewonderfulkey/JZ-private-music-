// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZCoreKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "JZCore", targets: ["JZCore"]),
        .library(name: "JZDomain", targets: ["JZDomain"]),
    ],
    targets: [
        .target(name: "JZCore"),
        .target(name: "JZDomain", dependencies: ["JZCore"]),
        .executableTarget(name: "MigrationDryRun", dependencies: ["JZCore", "JZDomain"]),
        .testTarget(name: "JZCoreTests", dependencies: ["JZCore"]),
        .testTarget(name: "JZDomainTests", dependencies: ["JZDomain"],
                    resources: [.copy("Fixtures")]),
    ]
)

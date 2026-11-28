// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LeikdagurCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .watchOS(.v10),
    ],
    products: [
        .library(name: "LeikdagurCore", targets: ["LeikdagurCore"]),
    ],
    targets: [
        .target(name: "LeikdagurCore"),
        .testTarget(
            name: "LeikdagurCoreTests",
            dependencies: ["LeikdagurCore"]
        ),
    ]
)

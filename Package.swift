// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "LocationManager",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14)
    ],
    products: [
        .library(name: "LocationManager", targets: ["LocationManager"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.0")
    ],
    targets: [
        .target(name: "LocationManager"),
        .testTarget(name: "LocationManagerTests", dependencies: ["LocationManager"], resources: [.copy("Fixtures")])
    ]
)

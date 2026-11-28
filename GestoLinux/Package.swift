// swift-tools-version: 6.0
import PackageDescription

let core: Target.Dependency = .product(name: "GestoCore", package: "GestoCore")

let package = Package(
    name: "GestoLinux",
    platforms: [.macOS(.v14)], // must match GestoCore, otherwise the macOS build fails
    products: [
        .executable(name: "gesto-linux-spike", targets: ["GestoLinuxSpike"]),
    ],
    dependencies: [.package(path: "../GestoCore")],
    targets: [
        .target(name: "GestoLinuxKit", dependencies: [core]),
        .testTarget(name: "GestoLinuxKitTests", dependencies: ["GestoLinuxKit", core]),
        .target(name: "CLinuxInput"),
        .target(name: "GestoLinuxSystem", dependencies: ["GestoLinuxKit", "CLinuxInput", core]),
        .executableTarget(name: "GestoLinuxSpike", dependencies: ["GestoLinuxSystem", "GestoLinuxKit"]),
        .testTarget(name: "GestoLinuxSystemTests", dependencies: ["GestoLinuxSystem", "GestoLinuxKit", "CLinuxInput", core]),
    ]
)

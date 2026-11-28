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
        // Fixtures are read through #filePath, so they are excluded instead of bundled as resources.
        .testTarget(name: "GestoLinuxKitTests", dependencies: ["GestoLinuxKit", core], exclude: ["Fixtures"]),
        .target(name: "CLinuxInput"),
        // libxcb (system library, headers in /usr/include) for the X11 active-app observer (issue #169).
        .target(name: "CXCB", linkerSettings: [.linkedLibrary("xcb", .when(platforms: [.linux]))]),
        .target(
            name: "GestoLinuxSystem",
            dependencies: ["GestoLinuxKit", "CLinuxInput", .target(name: "CXCB", condition: .when(platforms: [.linux])), core]
        ),
        .executableTarget(name: "GestoLinuxSpike", dependencies: ["GestoLinuxSystem", "GestoLinuxKit"]),
        .testTarget(name: "GestoLinuxSystemTests", dependencies: ["GestoLinuxSystem", "GestoLinuxKit", "CLinuxInput", core]),
    ]
)

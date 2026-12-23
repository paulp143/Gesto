// swift-tools-version: 6.0
import PackageDescription

let core: Target.Dependency = .product(name: "GestoCore", package: "GestoCore")

let package = Package(
    name: "GestoLinux",
    platforms: [.macOS(.v14)], // must match GestoCore, otherwise the macOS build fails
    products: [
        .executable(name: "gesto", targets: ["GestoLinuxDaemon"]),
        .executable(name: "gesto-testbed", targets: ["GestoTestbed"]),
        // Used by the desktop package (GTK agent and settings window), see Desktop/Package.swift.
        .library(name: "GestoAgentProtocol", targets: ["GestoAgentProtocol"]),
        .library(name: "GestoLinuxKit", targets: ["GestoLinuxKit"]),
        .library(name: "GestoLinuxSystem", targets: ["GestoLinuxSystem"]),
        // The update helper (issue #207): started by the agent while the setting is on, ends when it has nothing to do.
        .executable(name: "gesto-update", targets: ["GestoLinuxUpdater"]),
    ],
    dependencies: [.package(path: "../GestoCore")],
    targets: [
        // Messages between the daemon and the GTK agent (issue #172). Imports nothing, so both sides share it.
        .target(name: "GestoAgentProtocol"),
        .testTarget(name: "GestoAgentProtocolTests", dependencies: ["GestoAgentProtocol"]),
        .target(name: "GestoLinuxKit", dependencies: [core, "GestoAgentProtocol"]),
        // Fixtures are read through #filePath, so they are excluded instead of bundled as resources.
        .testTarget(name: "GestoLinuxKitTests", dependencies: ["GestoLinuxKit", "GestoAgentProtocol", core], exclude: ["Fixtures"]),
        .target(name: "CLinuxInput"),
        // libxcb (system library, headers in /usr/include) for the X11 active-app observer (issue #169).
        .target(name: "CXCB", linkerSettings: [
            .linkedLibrary("xcb", .when(platforms: [.linux])),
            // XInput 2 for the trigger keys (issue #282).
            .linkedLibrary("xcb-xinput", .when(platforms: [.linux])),
        ]),
        .target(
            name: "GestoLinuxSystem",
            // CLinuxUpdate is one system call, the atomic exchange of two folders, also used for the GNOME Shell
            // extension; it has no network code.
            dependencies: ["GestoLinuxKit", "GestoAgentProtocol", "CLinuxInput", .target(name: "CXCB", condition: .when(platforms: [.linux])), .target(name: "CLinuxUpdate", condition: .when(platforms: [.linux])), core]
        ),
        .executableTarget(name: "GestoLinuxDaemon", dependencies: ["GestoLinuxSystem", "GestoLinuxKit"]),
        // The daemon with scripted strokes and no input devices, for the tests in a headless GNOME Shell. Never shipped.
        .executableTarget(name: "GestoTestbed", dependencies: ["GestoLinuxSystem", "GestoLinuxKit", core]),
        // The update helper's code (issue #207): the only place with network code. The daemon does not depend
        // on it (`NetworkFreeDaemonTests`), so the daemon never touches the network.
        // Atomic directory exchange (renameat2) for the self-install; Swift's Glibc does not expose it.
        .target(name: "CLinuxUpdate"),
        .target(
            name: "GestoLinuxUpdate",
            dependencies: ["GestoLinuxKit", "GestoLinuxSystem", "GestoAgentProtocol", .target(name: "CLinuxUpdate", condition: .when(platforms: [.linux])), core]
        ),
        .executableTarget(name: "GestoLinuxUpdater", dependencies: ["GestoLinuxUpdate"]),
        .testTarget(name: "GestoLinuxUpdateTests", dependencies: ["GestoLinuxUpdate", "GestoLinuxKit", "GestoAgentProtocol", core]),
        .testTarget(name: "GestoLinuxSystemTests", dependencies: ["GestoLinuxSystem", "GestoLinuxKit", "GestoAgentProtocol", "CLinuxInput", core]),
    ]
)

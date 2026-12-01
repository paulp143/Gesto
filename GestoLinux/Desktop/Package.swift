// swift-tools-version: 6.0
import PackageDescription

// Linux desktop processes (issue #172): GTK 4 wrappers, the agent and the settings window.
// A separate package because the GTK system library needs pkg-config, which only Linux provides:
// in the main package every macOS build would warn about the missing gtk4-x11 pc file.
//
// Known, accepted warning on Linux: SwiftPM 6.0 reports "prohibited flag(s): -pthread" because the GLib
// pkg-config files list -pthread, which SwiftPM's flag allowlist rejects. SwiftPM drops the flag itself,
// and since glibc 2.34 it has no effect (threads live in libc), so nothing is lost.
let package = Package(
    name: "GestoLinuxDesktop",
    platforms: [.macOS(.v14)], // must match GestoLinux and GestoCore
    products: [
        .executable(name: "gesto-agent", targets: ["GestoLinuxAgent"]),
        .executable(name: "gesto-settings", targets: ["GestoLinuxSettings"]),
        // Developer probe for the trail window (issue #177); not packaged, removed once the agent draws the trail.
        .executable(name: "gesto-trail-probe", targets: ["GestoTrailProbe"]),
    ],
    dependencies: [.package(path: ".."), .package(path: "../../GestoCore")],
    targets: [
        .systemLibrary(name: "CGtk4", pkgConfig: "gtk4-x11", providers: [.apt(["libgtk-4-dev"])]),
        .target(
            name: "CGestoGtk",
            dependencies: ["CGtk4"],
            linkerSettings: [.linkedLibrary("X11"), .linkedLibrary("Xext"), .linkedLibrary("cairo")]
        ),
        .executableTarget(
            name: "GestoLinuxAgent",
            dependencies: ["CGestoGtk", .product(name: "GestoAgentProtocol", package: "GestoLinux")]
        ),
        .executableTarget(name: "GestoTrailProbe", dependencies: ["CGestoGtk", "CGtk4"]),
        // The settings window uses the same GestoCore and Linux layer as the daemon, through plain C widgets.
        .executableTarget(
            name: "GestoLinuxSettings",
            dependencies: [
                "CGestoGtk",
                .product(name: "GestoCore", package: "GestoCore"),
                .product(name: "GestoLinuxKit", package: "GestoLinux"),
                .product(name: "GestoLinuxSystem", package: "GestoLinux"),
            ]
        ),
    ]
)

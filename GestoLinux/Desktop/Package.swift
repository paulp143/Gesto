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
        // Manual check of the overlay's focus behavior (task 5); removed in task 37.
        .executable(name: "gesto-hud-probe", targets: ["GestoHudProbe"]),
    ],
    targets: [
        .systemLibrary(name: "CGtk4", pkgConfig: "gtk4-x11", providers: [.apt(["libgtk-4-dev"])]),
        .target(
            name: "CGestoGtk",
            dependencies: ["CGtk4"],
            linkerSettings: [.linkedLibrary("X11")]
        ),
        .executableTarget(name: "GestoHudProbe", dependencies: ["CGestoGtk"]),
    ]
)

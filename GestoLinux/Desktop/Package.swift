// swift-tools-version: 6.0
import PackageDescription

// Linux desktop processes (issue #172): GTK 4 wrappers, the agent and the settings window.
// A separate package because the GTK system library needs pkg-config, which only Linux provides:
// in the main package every macOS build would warn about the missing gtk4-x11 pc file.
//
// Known, accepted warning on Linux: SwiftPM 6.0 reports "prohibited flag(s): -pthread" because the GLib
// pkg-config files list -pthread, which SwiftPM's flag allowlist rejects. SwiftPM drops the flag itself,
// and since glibc 2.34 it has no effect (threads live in libc), so nothing is lost.
// Seven .pc files in the gtk4-x11 dependency closure list -pthread (glib-2.0, gmodule-no-export-2.0,
// graphene-1.0, gthread-2.0, liblzma, wayland-client, wayland-server). On amd64 the warning also names
// -mfpmath=sse, -msse and -msse2, which SwiftPM rejects for the same reason; the compiler's amd64 default
// already enables SSE2, so dropping them changes nothing.
let package = Package(
    name: "GestoLinuxDesktop",
    platforms: [.macOS(.v14)], // must match GestoLinux and GestoCore
    products: [
        .executable(name: "gesto-agent", targets: ["GestoLinuxAgent"]),
        .executable(name: "gesto-settings", targets: ["GestoLinuxSettings"]),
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
            // GestoLinuxKit brings GestoCore's OverlayPlacement: the same placement as the macOS overlays (issue #177).
            dependencies: [
                "CGestoGtk",
                .product(name: "GestoAgentProtocol", package: "GestoLinux"),
                .product(name: "GestoLinuxKit", package: "GestoLinux"),
                // The private socket of the update hub (issue #207).
                .product(name: "GestoLinuxSystem", package: "GestoLinux"),
            ]
        ),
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

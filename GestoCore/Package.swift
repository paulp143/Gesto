// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GestoCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GestoCore", targets: ["GestoCore"]),
    ],
    targets: [
        .target(name: "GestoCore"),
        .executableTarget(name: "ReleaseNotesCheck", dependencies: ["GestoCore"]),
        .testTarget(
            name: "GestoCoreTests",
            dependencies: ["GestoCore"],
            resources: [.copy("Fixtures"), .copy("ProfileFixtures"), .copy("ReleaseFixtures"), .copy("ReleaseNotesFixtures"), .copy("UsageFixtures"), .copy("TriggerFixtures"), .copy("CompatibilityFixtures")]
        ),
    ]
)

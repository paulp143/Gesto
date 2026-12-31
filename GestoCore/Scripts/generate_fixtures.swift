// Generates deterministic synthetic mouse-path fixtures for GestoCoreTests.
// Paths are straight legs between waypoints with seeded noise, sampled every 8 ms (125 Hz).
// Real recordings come from the Debug-only recorder in GestoMac (menu item "Mausbahnen aufzeichnen"); see MANUAL.md.
//
// Usage (from GestoCore/):
//   swift Scripts/generate_fixtures.swift Tests/GestoCoreTests/Fixtures
import Foundation

struct FixturePoint: Encodable {
    let x: Double
    let y: Double
    let timestamp: Double
}

struct Fixture: Encodable {
    let name: String
    let expected: [String]
    let expectedAction: String?
    let points: [FixturePoint]
}

struct FixtureSpec {
    let name: String
    let waypoints: [(Double, Double)]
    let stepsPerLeg: Int
    let noise: Double
    let seed: UInt64
    let expected: [String]
    let expectedAction: String?
}

/// 64-bit linear congruential generator (Knuth MMIX constants). Deterministic across platforms.
struct SeededGenerator {
    var state: UInt64

    mutating func nextUnit() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(UInt64(1) << 53)
    }
}

func rounded(_ value: Double, places: Double) -> Double {
    let factor = pow(10, places)
    return (value * factor).rounded() / factor
}

func makePoints(_ spec: FixtureSpec) -> [FixturePoint] {
    var raw: [(Double, Double)] = []
    for leg in 0..<(spec.waypoints.count - 1) {
        let (ax, ay) = spec.waypoints[leg]
        let (bx, by) = spec.waypoints[leg + 1]
        for step in 0..<spec.stepsPerLeg {
            let t = Double(step) / Double(spec.stepsPerLeg)
            raw.append((ax + (bx - ax) * t, ay + (by - ay) * t))
        }
    }
    raw.append(spec.waypoints[spec.waypoints.count - 1])

    var generator = SeededGenerator(state: spec.seed)
    var points: [FixturePoint] = []
    points.reserveCapacity(raw.count)
    for (index, (x, y)) in raw.enumerated() {
        let noiseX = (generator.nextUnit() * 2 - 1) * spec.noise
        let noiseY = (generator.nextUnit() * 2 - 1) * spec.noise
        points.append(FixturePoint(
            x: rounded(x + noiseX, places: 2),
            y: rounded(y + noiseY, places: 2),
            timestamp: rounded(Double(index) * 0.008, places: 3)
        ))
    }
    return points
}

let specs: [FixtureSpec] = [
    FixtureSpec(name: "right", waypoints: [(100, 100), (300, 100)], stepsPerLeg: 40, noise: 1.5, seed: 1, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "left", waypoints: [(300, 100), (100, 100)], stepsPerLeg: 40, noise: 1.5, seed: 2, expected: ["left"], expectedAction: "back"),
    FixtureSpec(name: "up", waypoints: [(200, 300), (200, 100)], stepsPerLeg: 40, noise: 1.5, seed: 3, expected: ["up"], expectedAction: nil),
    FixtureSpec(name: "down", waypoints: [(200, 100), (200, 300)], stepsPerLeg: 40, noise: 1.5, seed: 4, expected: ["down"], expectedAction: "openAppMenu"),
    FixtureSpec(name: "up_left", waypoints: [(300, 300), (300, 150), (150, 150)], stepsPerLeg: 30, noise: 1.5, seed: 5, expected: ["up", "left"], expectedAction: "undo"),
    FixtureSpec(name: "up_right", waypoints: [(150, 300), (150, 150), (300, 150)], stepsPerLeg: 30, noise: 1.5, seed: 6, expected: ["up", "right"], expectedAction: "redo"),
    FixtureSpec(name: "down_right", waypoints: [(150, 150), (150, 300), (300, 300)], stepsPerLeg: 30, noise: 1.5, seed: 7, expected: ["down", "right"], expectedAction: "searchMenu"),
    FixtureSpec(name: "up_down", waypoints: [(200, 300), (200, 150), (200, 300)], stepsPerLeg: 30, noise: 1.5, seed: 8, expected: ["up", "down"], expectedAction: "openSettings"),
    FixtureSpec(name: "right_wobbly", waypoints: [(100, 100), (120, 106), (140, 100), (160, 94), (180, 100), (200, 106), (220, 100), (240, 94), (260, 100), (280, 106), (300, 100)], stepsPerLeg: 4, noise: 1.0, seed: 9, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "diagonal_dominant", waypoints: [(100, 100), (220, 160)], stepsPerLeg: 30, noise: 1.0, seed: 10, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "diagonal_ambiguous", waypoints: [(100, 100), (200, 190)], stepsPerLeg: 30, noise: 0.0, seed: 11, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "diagonal_ambiguous_vertical", waypoints: [(100, 100), (190, 200)], stepsPerLeg: 30, noise: 0.0, seed: 15, expected: ["down"], expectedAction: "openAppMenu"),
    FixtureSpec(name: "jitter", waypoints: [(200, 200), (206, 203), (198, 205), (203, 197), (200, 200)], stepsPerLeg: 6, noise: 1.0, seed: 12, expected: [], expectedAction: nil),
    FixtureSpec(name: "right_pause_right", waypoints: [(100, 100), (200, 100), (200, 100), (320, 100)], stepsPerLeg: 20, noise: 1.0, seed: 13, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "right_hook", waypoints: [(100, 100), (250, 100), (250, 108)], stepsPerLeg: 30, noise: 1.0, seed: 14, expected: ["right"], expectedAction: "forward"),
    FixtureSpec(name: "left_right", waypoints: [(300, 200), (150, 200), (300, 200)], stepsPerLeg: 30, noise: 1.5, seed: 16, expected: ["left", "right"], expectedAction: "closeTab"),
    // The return leg stays under the 20 px direction threshold, so the stroke is still a plain left.
    FixtureSpec(name: "left_short_return", waypoints: [(300, 100), (150, 100), (165, 100)], stepsPerLeg: 30, noise: 1.0, seed: 17, expected: ["left"], expectedAction: "back"),
    // Documented side effects, not bugs (MANUAL.md: "Side effects of ←→ and →←"): a return of 45 px is past the
    // 20 px threshold plus the lag of the last anchor (up to about 25 px), so a Back stroke with a
    // recoil becomes ←→. Returns between 20 and about 45 px depend on where the last anchor fell. An aborted ←→↑ (last leg 8 px) is ←→ too.
    FixtureSpec(name: "left_overshoot_return", waypoints: [(300, 100), (150, 100), (195, 100)], stepsPerLeg: 30, noise: 1.0, seed: 18, expected: ["left", "right"], expectedAction: "closeTab"),
    FixtureSpec(name: "left_right_short_up", waypoints: [(300, 200), (150, 200), (300, 200), (300, 192)], stepsPerLeg: 30, noise: 1.0, seed: 19, expected: ["left", "right"], expectedAction: "closeTab"),
    FixtureSpec(name: "right_left", waypoints: [(150, 200), (300, 200), (150, 200)], stepsPerLeg: 30, noise: 1.5, seed: 20, expected: ["right", "left"], expectedAction: "reopenTab"),
]

guard CommandLine.arguments.count == 2 else {
    print("Usage: swift Scripts/generate_fixtures.swift <output-directory>")
    exit(1)
}

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

for spec in specs {
    let fixture = Fixture(name: spec.name, expected: spec.expected, expectedAction: spec.expectedAction, points: makePoints(spec))
    let data = try encoder.encode(fixture)
    try data.write(to: outputDirectory.appendingPathComponent("\(spec.name).json"))
}
print("Wrote \(specs.count) fixtures to \(outputDirectory.path)")

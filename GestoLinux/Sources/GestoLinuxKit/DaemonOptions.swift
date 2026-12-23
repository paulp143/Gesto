/// Command-line options of the `gesto` daemon (formerly `gesto-linux-spike`).
public struct DaemonOptions: Equatable, Sendable {
    /// `false` with `--no-grab`: read only, leave the real mouse untouched (the context menu then
    /// appears while drawing, which is expected in that mode).
    public var grabsDevices = true
    /// Accepted range of `--segment-length` in raw counts. The upper bound keeps every later conversion
    /// to an integer safe and is far beyond any useful value (80 counts are 20 px).
    public static let segmentLengthRange: ClosedRange<Double> = 1...10_000

    /// Minimum segment length in raw evdev counts (`--segment-length`). `nil` takes it from the settings
    /// (issue #177: tolerance in pixels × 4 counts, 80 by default); a value here wins over the settings.
    public var segmentLength: Double?
    /// Dead-man timer in seconds (`--timeout`); the kernel ends the process afterwards and releases
    /// every grab. `0` switches it off, which is the default for the daemon (the spike used 120 s).
    public var timeoutSeconds: UInt32 = 0
    /// `--print-active-app`: logs what names every activated window, for writing profiles: the WM_CLASS under X11,
    /// the identifiers the Shell extension reports under GNOME Wayland.
    public var printsActiveApp = false
    /// `false` with `--no-agent`: run without the tray, HUD and help bar process.
    public var startsAgent = true

    public init() {}

    /// `arguments` without `argv[0]`.
    public init(arguments: [String]) throws(DaemonOptionsError) {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--help", "-h":
                throw .helpRequested
            case "--no-grab":
                grabsDevices = false
            case "--print-active-app":
                printsActiveApp = true
            case "--no-agent":
                startsAgent = false
            case "--segment-length", "--timeout":
                guard index + 1 < arguments.count else { throw .missingValue(argument) }
                index += 1
                let value = arguments[index]
                if argument == "--timeout" {
                    guard let seconds = UInt32(value) else { throw .invalidValue(option: argument, value: value) }
                    timeoutSeconds = seconds
                } else {
                    guard let length = Double(value), length.isFinite, Self.segmentLengthRange.contains(length) else {
                        throw .invalidValue(option: argument, value: value)
                    }
                    segmentLength = length
                }
            default:
                throw .unknownArgument(argument)
            }
            index += 1
        }
    }

    public static let usage = """
    Usage: gesto [options]

      --no-grab               Read only; do not grab or mirror the mouse (default: grab)
      --segment-length <n>    Minimum stroke segment in raw counts, 1-10000 (default: from the settings, 80 = 20 px)
      --timeout <seconds>     Dead-man timer, 0 = off (default: 0)
      --print-active-app      Log the app of every activated window (X11, GNOME Wayland), for profiles
      --no-agent              Run without tray, HUD and help bar
      -h, --help              Show this help

    Release all mouse buttons before starting. Missing rights: see setup-permissions.sh.
    """
}

/// Errors of `DaemonOptions.init(arguments:)`.
public enum DaemonOptionsError: Error, Equatable, Sendable {
    case helpRequested
    case unknownArgument(String)
    case missingValue(String)
    case invalidValue(option: String, value: String)
}

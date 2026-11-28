/// Command-line options of `gesto-linux-spike`.
public struct SpikeOptions: Equatable, Sendable {
    /// `false` with `--no-grab`: read only, leave the real mouse untouched (the context menu then
    /// appears while drawing, which is expected in that mode).
    public var grabsDevices = true
    /// Minimum segment length in raw evdev counts (`--segment-length`).
    public var segmentLength: Double = 80
    /// Dead-man timer in seconds (`--timeout`); the kernel ends the process afterwards and releases
    /// every grab. `0` switches it off.
    public var timeoutSeconds: UInt32 = 120

    public init() {}

    /// `arguments` without `argv[0]`.
    public init(arguments: [String]) throws(SpikeOptionsError) {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--help", "-h":
                throw .helpRequested
            case "--no-grab":
                grabsDevices = false
            case "--segment-length", "--timeout":
                guard index + 1 < arguments.count else { throw .missingValue(argument) }
                index += 1
                let value = arguments[index]
                if argument == "--timeout" {
                    guard let seconds = UInt32(value) else { throw .invalidValue(option: argument, value: value) }
                    timeoutSeconds = seconds
                } else {
                    guard let length = Double(value), length.isFinite, length > 0 else {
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
    Usage: gesto-linux-spike [options]

      --no-grab               Read only; do not grab or mirror the mouse (default: grab)
      --segment-length <n>    Minimum stroke segment in raw counts (default: 80)
      --timeout <seconds>     Dead-man timer, 0 = off (default: 120)
      -h, --help              Show this help

    Run with sudo. Release all mouse buttons before starting.
    """
}

/// Errors of `SpikeOptions.init(arguments:)`.
public enum SpikeOptionsError: Error, Equatable, Sendable {
    case helpRequested
    case unknownArgument(String)
    case missingValue(String)
    case invalidValue(option: String, value: String)
}

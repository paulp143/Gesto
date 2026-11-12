/// File names (without extension) for exported recordings: recording_001, recording_002, ...
public enum FixtureFileNaming {
    public static let recordingPrefix = "recording_"

    /// `count` new names continuing after the highest `recording_<digits>` in `existing`
    /// (file names without extension). Never returns a name contained in `existing`.
    /// Numbers are zero-padded to 3 digits and grow beyond 999.
    public static func nextRecordingNames(count: Int, existing: Set<String>) -> [String] {
        guard count > 0 else { return [] }
        var highest = 0
        for name in existing where name.hasPrefix(recordingPrefix) {
            let suffix = name.dropFirst(recordingPrefix.count)
            // At most 15 digits, so `highest + 1` cannot overflow.
            guard !suffix.isEmpty, suffix.count <= 15, suffix.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(suffix)
            else { continue }
            highest = max(highest, number)
        }
        var names: [String] = []
        names.reserveCapacity(count)
        var next = highest + 1
        while names.count < count {
            let name = recordingPrefix + padded(next)
            if !existing.contains(name) { names.append(name) }
            next += 1
        }
        return names
    }

    private static func padded(_ number: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, 3 - digits.count)) + digits
    }
}

/// Device and inode of a file as /proc/locks prints them (issue #252).
public struct LockFileIdentity: Equatable, Sendable {
    public let major: UInt32
    public let minor: UInt32
    public let inode: UInt64

    public init(major: UInt32, minor: UInt32, inode: UInt64) {
        self.major = major
        self.minor = minor
        self.inode = inode
    }

    /// Decodes a glibc `dev_t` like `gnu_dev_major` and `gnu_dev_minor`: the shifted high parts are cut to 32 bits
    /// before masking. major = ((dev >> 8) & 0xfff) | (UInt32(dev >> 32) & ~0xfff),
    /// minor = (dev & 0xff) | (UInt32(dev >> 12) & ~0xff).
    public init(device: UInt64, inode: UInt64) {
        let major = UInt32(truncatingIfNeeded: (device >> 8) & 0xfff)
            | (UInt32(truncatingIfNeeded: device >> 32) & ~UInt32(0xfff))
        let minor = UInt32(truncatingIfNeeded: device & 0xff)
            | (UInt32(truncatingIfNeeded: device >> 12) & ~UInt32(0xff))
        self.init(major: major, minor: minor, inode: inode)
    }
}

/// Reads the text of /proc/locks (issue #252). Pure: the caller reads the file.
public enum ProcLocks {
    /// `true` if `text` holds a granted `FLOCK` `WRITE` lock on `file`. Waiter lines (`->`) never count.
    public static func hasExclusiveFlock(in text: String, on file: LockFileIdentity) -> Bool {
        exclusiveFlockHolder(in: text, on: file) != nil
    }

    /// The process id of the granted `FLOCK` `WRITE` lock on `file` (field 5 of the line), or nil. Waiter lines never
    /// count.
    public static func exclusiveFlockHolder(in text: String, on file: LockFileIdentity) -> Int32? {
        for line in text.split(separator: "\n") {
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard fields.count >= 6, fields[1] == "FLOCK", fields[3] == "WRITE" else { continue }
            let parts = fields[5].split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 3,
                  let major = UInt32(parts[0], radix: 16),
                  let minor = UInt32(parts[1], radix: 16),
                  let inode = UInt64(parts[2], radix: 10),
                  let pid = Int32(fields[4]) else { continue }
            if LockFileIdentity(major: major, minor: minor, inode: inode) == file {
                return pid
            }
        }
        return nil
    }
}

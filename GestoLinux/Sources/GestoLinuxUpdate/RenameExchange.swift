#if os(Linux)
import CLinuxUpdate
import Foundation
import GestoCore

/// Swaps two directories in one atomic step (issue #206): afterwards each path holds what the other held, and
/// at no moment is either missing. This is what makes the home install replaceable without a window in which
/// there is no Gesto.
enum RenameExchange {
    /// Both paths must exist on the same filesystem. Throws `UpdateInstallFailure.installFailed` otherwise;
    /// then nothing has changed.
    static func exchange(_ first: String, _ second: String) throws {
        guard gesto_rename_exchange(first, second) == 0 else { throw UpdateInstallFailure.installFailed }
    }
}
#endif

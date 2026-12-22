#if os(Linux)
import Glibc

/// A local, private socket for the update hub of the agent and the settings window (issue #207). Only
/// `AF_UNIX`: no network address is ever involved. The socket file belongs to the user (mode 0600 in
/// `$XDG_RUNTIME_DIR`), and a connecting peer's user id can be checked with `peerUserID`.
public enum UnixDomainSocket {
    /// `sockaddr_un.sun_path` holds 108 bytes including the terminating zero.
    static let maximumPathBytes = 107

    /// Listens on `path` (non-blocking, close-on-exec, backlog 4). A file already at `path` is removed only if
    /// it is a socket of this user, so a stale socket of a crashed agent does not block the start and nothing
    /// else is ever deleted. `nil` on any failure or if the path is too long.
    public static func listen(path: String) -> Int32? {
        guard var address = makeAddress(path) else { return nil }
        var status = stat()
        if lstat(path, &status) == 0 {
            guard (status.st_mode & S_IFMT) == S_IFSOCK, status.st_uid == getuid() else { return nil }
            unlink(path)
        }
        let descriptor = makeSocket()
        guard descriptor >= 0 else { return nil }
        // The umask is deliberately left alone: it is shared by the whole process, and a thread that starts a child
        // while it is changed hands the child a mask that strips permissions (a `tar` that unpacked executables
        // without their execute bit, seen as a flaky test). The mode is set right after `bind` instead; the socket
        // sits in `$XDG_RUNTIME_DIR` (0700) or the user's own config folder, so nobody else can reach it in between.
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, chmod(path, 0o600) == 0, Glibc.listen(descriptor, 4) == 0 else {
            if bound == 0 { unlink(path) }
            close(descriptor)
            return nil
        }
        return descriptor
    }

    /// Like `listen`, but the socket appears at `path` only when it is ready and private: it is set up at
    /// `path + ".new"` and then renamed. A file monitor that waits for `path` can connect at once. A file at `path`
    /// that is not a socket of this user stays, and the result is `nil`.
    public static func listenAtomically(path: String) -> Int32? {
        var status = stat()
        if lstat(path, &status) == 0 {
            guard (status.st_mode & S_IFMT) == S_IFSOCK, status.st_uid == getuid() else { return nil }
        }
        let temporary = path + ".new"
        guard let descriptor = listen(path: temporary) else { return nil }
        guard rename(temporary, path) == 0 else {
            unlink(temporary)
            close(descriptor)
            return nil
        }
        return descriptor
    }

    /// The next waiting client (non-blocking, close-on-exec), or `nil` if none waits.
    public static func accept(listening: Int32) -> Int32? {
        // `accept4` is a GNU extension that Swift's Glibc does not expose; the flags are set right after. The agent
        // starts its helper on the same thread, so the descriptor cannot leak into a child in between.
        let descriptor = Glibc.accept(listening, nil, nil)
        guard descriptor >= 0 else { return nil }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
        return descriptor
    }

    /// Connects to the socket at `path`; the descriptor is non-blocking and close-on-exec. `nil` if nobody
    /// listens there.
    public static func connect(path: String) -> Int32? {
        guard var address = makeAddress(path) else { return nil }
        let descriptor = makeSocket()
        guard descriptor >= 0 else { return nil }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Glibc.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    /// The user id of the process on the other end (`SO_PEERCRED`), or `nil` if the kernel cannot tell.
    public static func peerUserID(_ descriptor: Int32) -> UInt32? {
        var credentials = PeerCredentials()
        var size = socklen_t(MemoryLayout<PeerCredentials>.size)
        guard getsockopt(descriptor, SOL_SOCKET, SO_PEERCRED, &credentials, &size) == 0,
              size == socklen_t(MemoryLayout<PeerCredentials>.size) else { return nil }
        return credentials.uid
    }

    /// Writes `line` without blocking and without raising `SIGPIPE`. `false` if it did not go through whole;
    /// the receiver then drops the broken line at the next newline.
    public static func sendLine(_ line: String, on descriptor: Int32) -> Bool {
        let bytes = Array(line.utf8)
        let written = bytes.withUnsafeBytes { send(descriptor, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
        return written == bytes.count
    }

    /// `struct ucred` of `<sys/socket.h>` (a GNU type that Swift's Glibc does not expose): process, user, group.
    private struct PeerCredentials {
        var pid: Int32 = 0
        var uid: UInt32 = 0
        var gid: UInt32 = 0
    }

    private static func makeSocket() -> Int32 {
        socket(AF_UNIX, Int32(SOCK_STREAM.rawValue) | Int32(SOCK_CLOEXEC.rawValue) | Int32(SOCK_NONBLOCK.rawValue), 0)
    }

    private static func makeAddress(_ path: String) -> sockaddr_un? {
        let bytes = Array(path.utf8)
        guard !bytes.isEmpty, bytes.count <= maximumPathBytes, !bytes.contains(0) else { return nil }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
        }
        return address
    }
}
#endif

#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import GestoLinuxSystem

@Suite("UnixDomainSocket")
struct UnixDomainSocketTests {
    /// A short directory in /tmp (a socket path holds at most 107 bytes); removed by the caller.
    private func makeDirectory() throws -> String {
        var template = Array("/tmp/gesto-sock-XXXXXX".utf8CString)
        let created = try #require(mkdtemp(&template))
        return String(cString: created)
    }

    private func readLine(from descriptor: Int32) -> String {
        var buffer = [UInt8](repeating: 0, count: 256)
        for _ in 0..<200 {
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 { return String(decoding: buffer[0..<count], as: UTF8.self) }
            usleep(5_000)
        }
        return ""
    }

    @Test func listenAcceptConnectExchangeLines() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/hub.sock"
        let server = try #require(UnixDomainSocket.listen(path: path))
        defer { close(server) }
        #expect(UnixDomainSocket.accept(listening: server) == nil)
        let client = try #require(UnixDomainSocket.connect(path: path))
        defer { close(client) }
        let accepted = try #require(UnixDomainSocket.accept(listening: server))
        defer { close(accepted) }
        #expect(UnixDomainSocket.sendLine("ping\n", on: client))
        #expect(readLine(from: accepted) == "ping\n")
        #expect(UnixDomainSocket.sendLine("pong\n", on: accepted))
        #expect(readLine(from: client) == "pong\n")
    }

    @Test func aStaleSocketFileIsReplaced() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/hub.sock"
        let first = try #require(UnixDomainSocket.listen(path: path))
        close(first)
        // The file of the closed socket is still there, as after a crash.
        #expect(FileManager.default.fileExists(atPath: path))
        let second = try #require(UnixDomainSocket.listen(path: path))
        defer { close(second) }
        #expect(UnixDomainSocket.connect(path: path).map { close($0) } != nil)
    }

    @Test func aForeignFileIsNotDeleted() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/hub.sock"
        try Data("precious".utf8).write(to: URL(fileURLWithPath: path))
        #expect(UnixDomainSocket.listen(path: path) == nil)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "precious")
    }

    @Test func theSocketFileIsOwnerOnly() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/hub.sock"
        let server = try #require(UnixDomainSocket.listen(path: path))
        defer { close(server) }
        var status = stat()
        #expect(lstat(path, &status) == 0)
        #expect(status.st_mode & 0o777 == 0o600)
        #expect(status.st_uid == getuid())
    }

    @Test func anAtomicSocketIsCompleteWhenItAppears() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/shell.sock"
        let stale = try #require(UnixDomainSocket.listen(path: path))
        close(stale)
        let server = try #require(UnixDomainSocket.listenAtomically(path: path))
        defer { close(server) }
        var status = stat()
        #expect(lstat(path, &status) == 0)
        #expect(status.st_mode & 0o777 == 0o600)
        #expect(!FileManager.default.fileExists(atPath: path + ".new"))
        let client = try #require(UnixDomainSocket.connect(path: path))
        close(client)
    }

    @Test func anAtomicSocketDoesNotReplaceAForeignFile() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/shell.sock"
        try Data("precious".utf8).write(to: URL(fileURLWithPath: path))
        #expect(UnixDomainSocket.listenAtomically(path: path) == nil)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "precious")
        #expect(!FileManager.default.fileExists(atPath: path + ".new"))
    }

    @Test func peerUserIDIsOwnUID() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/hub.sock"
        let server = try #require(UnixDomainSocket.listen(path: path))
        defer { close(server) }
        let client = try #require(UnixDomainSocket.connect(path: path))
        defer { close(client) }
        let accepted = try #require(UnixDomainSocket.accept(listening: server))
        defer { close(accepted) }
        #expect(UnixDomainSocket.peerUserID(accepted) == getuid())
        #expect(UnixDomainSocket.peerUserID(client) == getuid())
    }

    @Test func connectingToAMissingSocketFails() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        #expect(UnixDomainSocket.connect(path: directory + "/missing.sock") == nil)
    }

    @Test func aTooLongPathIsRefused() {
        let path = "/tmp/" + String(repeating: "a", count: 120)
        #expect(UnixDomainSocket.listen(path: path) == nil)
        #expect(UnixDomainSocket.connect(path: path) == nil)
    }
}
#endif

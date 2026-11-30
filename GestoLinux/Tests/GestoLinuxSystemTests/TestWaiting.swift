#if os(Linux)
import Glibc

/// Blocks until `fd` is readable or the timeout passes. Test-only; production code never waits like this.
func waitReadable(_ fd: Int32, timeoutMilliseconds: Int32 = 2000) -> Bool {
    var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    return poll(&descriptor, 1, timeoutMilliseconds) == 1
}

/// Checks `condition` every 10 ms until it holds or the timeout passes. Test-only: Swift Testing 6.0
/// has no timeout for `confirmation`, and main-actor callbacks need the actor to be free to run.
@MainActor
func eventually(timeoutMilliseconds: Int = 2000, _ condition: @MainActor () -> Bool) async -> Bool {
    var waited = 0
    while waited < timeoutMilliseconds {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
        waited += 10
    }
    return condition()
}
#endif

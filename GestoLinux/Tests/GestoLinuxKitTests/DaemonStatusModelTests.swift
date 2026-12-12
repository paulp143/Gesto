import Testing
@testable import GestoLinuxKit

@Suite("Daemon status model")
struct DaemonStatusModelTests {
    @Test func textsAreExact() {
        #expect(DaemonStatusModel.runningText == "Gesto läuft")
        #expect(DaemonStatusModel.notRunningText == "Gesto läuft nicht")
        #expect(DaemonStatusModel.startButtonTitle == "Starten")
        #expect(DaemonStatusModel.statusText(.running) == "Gesto läuft")
        #expect(DaemonStatusModel.statusText(.notRunning) == "Gesto läuft nicht")
        #expect(DaemonStatusModel.startCheckDelayMilliseconds == 500)
    }

    @Test func startButtonOnlyWhenNotRunning() {
        #expect(!DaemonStatusModel.showsStartButton(.running))
        #expect(DaemonStatusModel.showsStartButton(.notRunning))
    }

    @Test func exitZeroHasNoText() {
        #expect(DaemonStatusModel.exitText(code: 0, executablePath: "/usr/bin/gesto") == nil)
    }

    @Test func exitCodeAndSignalTexts() {
        #expect(DaemonStatusModel.exitText(code: 1, executablePath: "/usr/bin/gesto")
            == "Gesto wurde beendet (Code 1). Starte /usr/bin/gesto im Terminal, um die Meldung zu sehen.")
        #expect(DaemonStatusModel.exitText(code: -1, executablePath: "/usr/bin/gesto")
            == "Gesto wurde unerwartet beendet. Starte /usr/bin/gesto im Terminal, um die Meldung zu sehen.")
    }

    @Test func spawnFailedTextNamesThePath() {
        #expect(DaemonStatusModel.spawnFailedText(executablePath: "/opt/g/gesto")
            == "Gesto konnte nicht gestartet werden. Starte /opt/g/gesto im Terminal, um die Meldung zu sehen.")
    }
}

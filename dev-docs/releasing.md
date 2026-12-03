# Ein Release veröffentlichen

Ablauf für einen neuen Release `vX.Y.Z` und die Pflege des Homebrew-Taps (Issue #135). Die Signierung und das Zertifikat stehen in [docs/signing.md](../docs/signing.md); das Zertifikat wechselt nie.

## Release erzeugen

Zuerst ein Release-Issue aus der Vorlage „Release“ anlegen und darin die [Release-Checkliste](#release-checkliste) abhaken.

1. Sicherstellen, dass `main` grün ist (CI) und die Version in der README und den Release-Notizen stimmt.
2. Tag setzen und pushen: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. Den Workflow „Release“ abwarten. Er baut die universelle App, signiert sie, erzeugt `Gesto-X.Y.Z.dmg` und `Gesto-X.Y.Z.zip` (das Archiv für das In-App-Update) samt `.sha256`-Dateien und legt einen Entwurf an.
4. Den Entwurf auf GitHub prüfen und den Smoke-Test nach [smoke-test.md](smoke-test.md) durchführen.
5. Erst danach veröffentlichen und den Homebrew-Tap aktualisieren.

## Release-Checkliste

Diese Liste ist die einzige Stelle; die Issue-Vorlage `.github/ISSUE_TEMPLATE/release.md` übernimmt sie. Ein Release wird erst veröffentlicht, wenn alles abgehakt ist und keine Blocker offen sind.

1. Release-Issue aus der Vorlage „Release“ angelegt.
2. CI auf `main` ist grün, auch die macOS-Matrix (macos-latest und macos-15).
3. Coverage geprüft: Die Job-Zusammenfassungen von `core-linux` und `app-macos` liegen auf oder über `scripts/ci/coverage-threshold.txt`, und jede neue Logikdatei unter 60 % ist begründet (siehe [coverage-baseline.md](coverage-baseline.md)).
4. Tag gepusht und das Environment `release` freigegeben.
5. Smoke-Test nach [smoke-test.md](smoke-test.md) mit der `.dmg` aus dem Entwurf durchgeführt: der Standardlauf immer, die Erweiterte Prüfung vor öffentlichen Releases und bei Änderungen an Onboarding, Berechtigung, Anmeldestart oder Einstellungen. Ergebnis im Release-Issue festgehalten (Version, Datum, macOS-Version, Befund).
6. Erst danach den Entwurf veröffentlichen. Testreleases bleiben Entwürfe und werden gelöscht (siehe „Testreleases“).
7. Nach dem Veröffentlichen sofort den Homebrew-Tap aktualisieren (siehe „Homebrew-Tap aktualisieren“), dann das Release-Issue schließen. Entfällt bei Testreleases.

## Freigabe-Hürde in release.yml (#160)

Entschieden am 01.12.2026: **keine zusätzliche Hürde.** Der Job in `release.yml` nutzt das Environment `release` mit Pflicht-Prüfer und nur für Tags. Er hält vor der Nutzung der Signier-Secrets an, bis die Freigabe erteilt ist. Der Workflow legt außerdem nur einen Entwurf an. Veröffentlicht wird von Hand nach dem Smoke-Test. Eine zweite Freigabe vor dem Veröffentlichen brächte nichts zusätzlich.

## Testreleases

Ein **veröffentlichtes** Release wird `releases/latest` und löst bei allen Nutzern mit eingeschalteter Update-Prüfung einen Hinweis aus. Testreleases (z. B. `v0.0.1`) bleiben deshalb Entwürfe und werden danach mit `gh release delete vX.Y.Z --yes --cleanup-tag` gelöscht. Entwürfe ignorieren sowohl die GitHub-API als auch `ReleaseFeed`. Dasselbe gilt für die Update-Prüfung auf Linux (Phase 11a): Sie fragt dieselbe Stelle und zeigt für das `.deb` den Befehl `sudo apt install ./gesto_X.Y.Z_amd64.deb`, deshalb muss jedes veröffentlichte Release ein `.deb` mit diesem Namen enthalten (`publish-draft.sh --require-deb` stellt das sicher). Das `.deb` enthält jetzt auch `gesto-update`. Ohne `--cleanup-tag` bleibt der Tag stehen, und `--generate-notes` des nächsten Releases vergleicht gegen ihn.

## Homebrew-Tap aktualisieren

Der Tap ist das öffentliche Repository `paulp143/homebrew-gesto` mit dem Ordner `Casks/`. Er wird mit jedem **veröffentlichten** Release aktualisiert, direkt nach dem Veröffentlichen und ohne weitere Rückfrage: Wer das Release veröffentlicht (auch Claude), aktualisiert im selben Zug den Tap. Die Freigabe zum Veröffentlichen gilt auch für den Tap. Testreleases und Entwürfe kommen nie in den Tap.

Der Tap-Klon liegt neben dem Projekt unter `../homebrew-gesto` (sonst `gh repo clone paulp143/homebrew-gesto ../homebrew-gesto`).

1. Tap-Klon aktualisieren und prüfen, dass Commits die GitHub-noreply-Adresse tragen (der Tap ist öffentlich):
   `git -C ../homebrew-gesto pull --ff-only && git -C ../homebrew-gesto config user.email`
   Steht dort nicht die noreply-Adresse, sie vor dem Commit lokal im Tap-Klon setzen.
2. Prüfsumme des veröffentlichten Releases in einen frischen Ordner laden und mit den Release-Notizen vergleichen:
   `dir=$(mktemp -d) && gh release download vX.Y.Z -p 'Gesto-X.Y.Z.dmg.sha256' -D "$dir"`
3. Cask schreiben:
   `scripts/release/make-cask.sh --version X.Y.Z --checksum-file "$dir/Gesto-X.Y.Z.dmg.sha256" --output ../homebrew-gesto/Casks/gesto.rb`
4. Stil prüfen, im Tap-Klon: `brew style Casks/gesto.rb` (keine Befunde).
5. Im Tap committen und pushen: `git commit -am "Update gesto to X.Y.Z" && git push`.
6. Veröffentlichte Cask prüfen, ohne Homebrew dauerhaft zu verändern:
   ```bash
   export HOMEBREW_NO_AUTO_UPDATE=1
   brew tap paulp143/gesto && brew trust paulp143/gesto
   brew audit --cask --strict --online paulp143/gesto/gesto
   brew install --cask --dry-run paulp143/gesto/gesto
   brew untrust paulp143/gesto; brew untrust --cask paulp143/gesto/gesto; brew untap paulp143/gesto
   ```
   Der Audit lädt die `.dmg` und vergleicht die Prüfsumme. Der Trockenlauf zeigt, dass der Befehl aus der README funktioniert, ohne das installierte Gesto zu ersetzen.
7. Im Release-Issue den Punkt „Homebrew tap updated“ abhaken und den Tap-Commit nennen.

Schlägt ein Schritt fehl, wird der Tap nicht gepusht oder der Push mit einem neuen Commit korrigiert; der Fehler kommt ins Release-Issue.

## Einmalige Einrichtung des Taps

1. Öffentliches Repository `paulp143/homebrew-gesto` anlegen (das ist eine Ausgabe nach außen, vorher bestätigen).
2. Ordner `Casks/` anlegen und die erste `gesto.rb` wie oben mit `make-cask.sh` erzeugen.
3. In die README des Taps den Installationsbefehl schreiben: `brew install --cask paulp143/gesto/gesto`.
4. Nach dem ersten Release prüfen wie in Schritt 6 oben.

Gesto ist nicht notarisiert, deshalb gilt auch bei Homebrew der Ablauf aus der Anleitung „First launch“. Der Cask weist in den Hinweisen (`caveats`) darauf hin.

## Offizieller Homebrew-Katalog

Der offizielle Katalog `homebrew/cask` verlangt nach Web-Quellen eine Gatekeeper-taugliche, also notarisierte App und setzt das ab 2026-09-01 durch. **Das ist unbestätigt.** Deshalb gibt es vorerst nur den eigenen Tap. Prüfen, bevor eine Aufnahme in den offiziellen Katalog versucht wird.

## Website prüfen

Die Seite liegt in `docs/` und wird über GitHub Pages ausgeliefert. Vor jeder Änderung an `docs/` läuft `scripts/tests/run-all.sh`:

- `test-site.sh` erlaubt in `docs/` nur eine feste Dateiliste, prüft das HTML mit einer Erlaubnisliste (`scripts/tests/site-html-check.py`: Tags, Attribute, Links, genau die erwartete Content-Security-Policy) und sperrt in `site.js` Netzwerk, Speicher, Codeauswertung und das Nachladen von Ressourcen.
- `test-site-recognizer.sh` und `test-site-tryout.sh` führen `site.js` mit JavaScriptCore (`osascript`, nur macOS) aus. Die Erkennung der Geste ist ein Port von `GestureRecognizer.swift`; die Konstanten und die aufgezeichneten Striche aus `GestoCore/Tests/GestoCoreTests/Fixtures/` werden verglichen.
- `test-first-launch-guide.sh` hält die Anleitung „First launch“ in README und Website textgleich.

Grenze: Pages setzt keine eigenen Antwort-Header. Die Content-Security-Policy steht deshalb in einem `<meta>`-Tag und kann `frame-ancestors` nicht ausdrücken, die Seite lässt sich also von anderen Seiten einbetten. Auf der Seite gibt es nichts, das einen Zustand ändert; das Risiko beschränkt sich auf eine täuschend ähnliche Einbettung des Download-Knopfs.

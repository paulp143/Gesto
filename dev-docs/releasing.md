# Ein Release veröffentlichen

Ablauf für einen neuen Release `vX.Y.Z` und die Pflege des Homebrew-Taps (Issue #135). Die Signierung und das Zertifikat stehen in [docs/signing.md](../docs/signing.md); das Zertifikat wechselt nie.

## Versionsnummer festlegen

Gesto folgt [Semantic Versioning 2.0.0](https://semver.org/lang/de/) (`MAJOR.MINOR.PATCH`). Die Version steht nur im Git-Tag `vX.Y.Z`; der Workflow reicht sie an `MARKETING_VERSION` und die Dateinamen weiter (`project.yml` bleibt bei `0.0.0`). Das Tag-Muster `v*.*.*` in `release.yml` löst den Workflow aus.

**Grundregeln (SemVer):**

- Versionen steigen immer. Ein veröffentlichtes `vX.Y.Z` wird nie geändert, verschoben oder wiederverwendet; ein Fehler wird mit einer neuen Version behoben.
- Beim Erhöhen einer Stelle werden alle Stellen rechts davon auf `0` gesetzt (`0.1.2` → `0.2.0`).
- Keine führenden Nullen (`0.1.2`, nicht `0.01.2`).

**Regeln (ab `1.0.0`, `MAJOR` ≥ 1):** Die Schnittstelle ist stabil, SemVer gilt vollständig:

| Änderung | Erhöhen |
| --- | --- |
| Inkompatible Änderung an der öffentlichen Schnittstelle | `MAJOR` (`1.4.2` → `2.0.0`) |
| Neue, abwärtskompatible Funktion; Teile der Schnittstelle als veraltet markiert | `MINOR` (`1.4.2` → `1.5.0`) |
| Abwärtskompatible Fehlerbehebung ohne neues Verhalten | `PATCH` (`1.4.2` → `1.4.3`) |

**Öffentliche Schnittstelle von Gesto** (nur Änderungen hier können inkompatibel sein). Verbindliche Referenz ist [public-interface.md](public-interface.md) mit den Regeln je Fläche; diese Liste ist die Kurzfassung:

- Das Profil-Format (JSON-Schlüssel, Aktionsnamen, Bundle-ID-/`WM_CLASS`-Zuordnung) und das Format der Nutzer-Einstellungen und -Bindungen auf der Platte, soweit eine ältere Datei nach dem Update nicht mehr gelesen oder anders gedeutet wird.
- Die Standardbelegung der Gesten, wenn sie bestehende Nutzer-Gewohnheiten bricht (eine Geste löst eine andere Aktion aus oder fällt weg).
- Der lokale Socket-Vertrag zwischen Daemon und Agent unter Linux, der Name der Release-Dateien (`Gesto-X.Y.Z.dmg`, `Gesto-X.Y.Z.zip`, `gesto_X.Y.Z_amd64.deb`, `gesto-X.Y.Z-linux-amd64.tar.gz`) und das Update-Format, das ältere Versionen lesen müssen.

Nicht dazu gehören: Oberfläche, Texte, interne Swift-APIs von `GestoCore`, Build-Skripte.

**Vorgehen:**

1. Letztes veröffentlichtes Release bestimmen: `gh release list --exclude-drafts --limit 1` (nicht `git tag`, dort stehen auch Testtags).
2. Änderungen seitdem durchsehen: `git log --oneline vLETZTE..main`. Die **höchste** passende Zeile der Tabelle gewinnt (eine neue Funktion plus drei Fehlerbehebungen ergibt `MINOR`).
3. Die neue Version im Release-Issue nennen, bevor das Tag gesetzt wird.
4. `MAJOR` erhöhen (inkompatible Änderung) ist eine Entscheidung des Nutzers; nie selbst festlegen, sondern nachfragen.

**Vorabversionen und Testreleases:** Eine Vorabversion hängt einen Bindestrich und Bezeichner an die geplante Version (`v0.2.0-rc.1`). Sie sortiert vor `v0.2.0`. Für Testläufe der Pipeline gilt weiter der Abschnitt „Testreleases“; Testtags bleiben Entwürfe und werden gelöscht, damit sie keine Version „verbrauchen“, die später echt veröffentlicht wird. Build-Metadaten (`+…`) werden nicht verwendet.

### Verlauf: Regeln bis 0.7.0

**Solange `MAJOR` = 0 ist (Stand jetzt: Initialentwicklung nach SemVer 4):** Alles darf sich jederzeit ändern, die öffentliche Schnittstelle gilt nicht als stabil. Wir nutzen die Stellen so:

| Änderung seit dem letzten Release | Erhöhen | Beispiel |
| --- | --- | --- |
| Nur Fehlerbehebungen, Dokumentation, Tests, interne Umbauten, neue Profile oder Standard-Gesten-Anpassungen ohne neues Verhalten | `PATCH` | `0.1.2` → `0.1.3` |
| Neue Funktion oder neues Verhalten für Nutzer (z. B. neuer Einstellungsbereich, neue Plattform-Funktion, neue Aktionsart) | `MINOR` | `0.1.2` → `0.2.0` |
| Inkompatible Änderung an der öffentlichen Schnittstelle (siehe unten) | `MINOR` | `0.1.2` → `0.2.0` |
| `MAJOR` | bleibt `0` | |

## Neuerungen schreiben (ReleaseNotes.md)

`ReleaseNotes.md` im Repo-Root enthält die Neuerungen je Version auf Deutsch, `ReleaseNotes.en.md` dieselben Neuerungen auf Englisch (#266). Gesto zeigt die Datei, die zur Sprache der Oberfläche passt, nach einem Update einmal an (macOS und Linux) und im Tab „Über Gesto“ über „Neuerungen“. Fehlt die Datei der Sprache oder hat sie keinen gültigen Abschnitt, zeigt Gesto die andere. Beide Dateien sind Nutzertext und deshalb dokumentierte Ausnahmen von der Regel „alles auf Englisch“.

- Ein Abschnitt je Version, neueste oben: `## X.Y.Z` (ohne `v`, ohne führende Nullen).
- Darunter höchstens je eine Gruppe in dieser Reihenfolge: `### Neu`, `### Verbessert`, `### Behoben` (englisch `### New`, `### Improved`, `### Fixed`). Jede Gruppe hat mindestens einen Eintrag `- Text`.
- Nutzersichtbare Änderungen, kurz, auf Deutsch. Plattformbezogene Punkte beginnen mit „(nur macOS)“ oder „(nur Linux)“ (englisch „(macOS only)“ oder „(Linux only)“), ab 1.5.0; bis 1.4.0 stand der Hinweis am Ende. Reine CI-, Test-, Doku- und Release-Technik gehört nicht hinein.
- Die englische Datei hat dieselben Versionen, in jeder Version dieselben Gruppen und in jeder Gruppe gleich viele Einträge wie die deutsche. Titelzeile `# What's New in Gesto`. Englisch nach dem Glossar in `dev-docs/localization.md`, sobald es existiert (Phase 16).
- Keine Formatierung im Text: kein `**`, `__`, Backticks und keine Links `](`.

Der Agent schreibt den Abschnitt in beiden Dateien aus den gemergten PRs und geschlossenen Issues seit dem letzten Tag. Der Nutzer liest beide gegen. Die Befehle zum Sammeln:

```bash
git log --first-parent --format='%h %s' vLETZTE..main
gh pr view N --json number,title,body,closingIssuesReferences
```

Prüfen mit `scripts/release/check-release-notes.sh --version X.Y.Z`. Die Prüfung meldet jedes Problem mit Zeilennummer.

## Release erzeugen

Zuerst ein Release-Issue aus der Vorlage „Release“ anlegen und darin die [Release-Checkliste](#release-checkliste) abhaken.

1. Version `X.Y.Z` nach „Versionsnummer festlegen“ bestimmen.
2. Sicherstellen, dass `main` grün ist (CI) und die Version in der README stimmt.
3. Den Abschnitt `## X.Y.Z` in `ReleaseNotes.md` und `ReleaseNotes.en.md` schreiben (siehe „Neuerungen schreiben“), den Nutzer beide gegenlesen lassen und per PR nach `main` bringen. `scripts/release/check-release-notes.sh --version X.Y.Z` muss grün sein. Der Workflow bricht sonst vor dem Build ab.
4. Tag setzen und pushen: `git tag vX.Y.Z && git push origin vX.Y.Z`.
5. Den Workflow „Release“ abwarten. Er prüft zuerst `ReleaseNotes.md` und `ReleaseNotes.en.md`, baut danach die universelle App, signiert sie, erzeugt `Gesto-X.Y.Z.dmg` und `Gesto-X.Y.Z.zip` (das Archiv für das In-App-Update) samt `.sha256`-Dateien und legt einen Entwurf an. Unter Linux kommen das `.deb` und, wenn der Signaturschlüssel im Repo liegt, `gesto-X.Y.Z-linux-amd64.tar.gz` mit `.sha256` und `.sig` dazu (siehe „Linux-Update-Archiv“). Das Linux-Archiv und das `.deb` enthalten `share/gesto/ReleaseNotes.md` und `share/gesto/ReleaseNotes.en.md`.
6. Den Entwurf auf GitHub prüfen, die Herkunftsnachweise kontrollieren (Release-Checkliste, Punkt 6) und den Smoke-Test nach [smoke-test.md](smoke-test.md) durchführen.
7. Erst danach veröffentlichen und den Homebrew-Tap aktualisieren.

## Linux-Update-Archiv

Das Archiv `gesto-X.Y.Z-linux-amd64.tar.gz` ist das Paket für das Selbst-Update der Home-Ordner-Installation. Es ist reproduzierbar gebaut (`scripts/release/make-linux-archive.sh`) und enthält `install-user.sh`, die Binaries, `share/gesto/update-key.gpg` und `share/gesto/update-key.fingerprint`.

- **Wann es entsteht:** Der Job `build-linux` baut es in jedem Lauf. Es wird **nur signiert und veröffentlicht, wenn beide Dateien im Repo liegen**: `GestoLinux/Resources/update-key.gpg` (der öffentliche Schlüssel) und `scripts/release/linux-signing-key.fingerprint` (sein Fingerabdruck, 40 Großbuchstaben-Hex). Fehlt eine davon, bricht der Lauf mit `--require-key` ab, sobald ein Schlüssel da ist, oder das Archiv bleibt ohne Signatur aus der Release-Seite.
- **Der Job `sign-linux`** läuft nur mit Schlüssel im Repo, im Environment `release` (Pflicht-Prüfer, nur Tags). Er prüft zuerst das Archiv gegen den Tag (`verify-linux-archive-content.sh`: Schlüssel, Fingerabdruck und Version müssen die des Tags sein), signiert danach mit den Secrets `LINUX_SIGNING_KEY` und `LINUX_SIGNING_KEY_PASSPHRASE` und prüft die Signatur mit dem Schlüssel aus dem Repo. Nur das Secret-Paar sieht dieser Job.
- **Die Veröffentlichung** verlangt bei einem signierten Lauf das Archiv, die Signatur und die Prüfsumme (`publish-draft.sh --require-linux-update`). Ein Archiv ohne Signatur kommt nie auf die Release-Seite.
- **Das Build-Image** ist per Digest gepinnt. Wird es geändert, den Digest in `release.yml` bewusst nachziehen.
- **Der Schlüssel wechselt nicht.** Eine Rotation ist nicht vorgesehen; sie bräuchte eine eigene Entscheidung und eine Ankündigung in `SECURITY.md`. Der Schlüssel wird nur einmal erzeugt; die Schritte stehen in „Signaturschlüssel erzeugen“.

## Signaturschlüssel erzeugen

Einmalig auf dem Mac, nicht in einem Agenten-Lauf. Der private Schlüssel verlässt den Rechner nur als GitHub-Secret.

1. Eigenes GnuPG-Heim anlegen und den Schlüssel erzeugen (ohne Ablauf, Passphrase setzen):

   ```bash
   export GNUPGHOME="$HOME/.gesto-release-gnupg" && mkdir -m 700 -p "$GNUPGHOME"
   gpg --quick-gen-key "Gesto Linux Release Signing" ed25519 sign never
   ```

   Erwartet: Passphrase-Dialog, danach eine Zeile `pub ed25519 … [SC]` und der 40-stellige Fingerabdruck.
2. Öffentliche Dateien ins Repo schreiben:

   ```bash
   cd ~/projects/Gesto-linux-self-update && export GNUPGHOME="$HOME/.gesto-release-gnupg"
   gpg --with-colons --fingerprint "Gesto Linux Release Signing" | awk -F: '/^fpr:/ {print $10; exit}' > scripts/release/linux-signing-key.fingerprint
   gpg --export "Gesto Linux Release Signing" > GestoLinux/Resources/update-key.gpg
   cat scripts/release/linux-signing-key.fingerprint && ls -l GestoLinux/Resources/update-key.gpg
   ```

   Erwartet: 40 Hex-Zeichen (Großbuchstaben) und eine Schlüsseldatei von einigen hundert Bytes.
3. Geheimen Schlüssel und Passphrase als Secrets im Environment `release` setzen (das Repo muss das Environment schon haben):

   ```bash
   export GNUPGHOME="$HOME/.gesto-release-gnupg"
   gpg --armor --export-secret-keys "Gesto Linux Release Signing" | gh secret set LINUX_SIGNING_KEY --env release -R paulp143/Gesto
   gh secret set LINUX_SIGNING_KEY_PASSPHRASE --env release -R paulp143/Gesto
   ```

   Erwartet: zweimal `✓ Set Actions secret …`. Die zweite Zeile fragt die Passphrase ab.
4. Das GnuPG-Heim `$HOME/.gesto-release-gnupg` gesichert ablegen (Passwortmanager oder verschlüsseltes Backup). Ohne es lässt sich kein Archiv mehr signieren, und ein verlorener Schlüssel kann nicht ersetzt werden, ohne alle Installationen neu aufzusetzen.
5. Die beiden öffentlichen Dateien committen (`Add the Linux release signing key`). Danach prüfen, dass ein Test-Tag ein signiertes Archiv mit `.sig` liefert, bevor ein echtes Release erzeugt wird.

## Release-Checkliste

Diese Liste ist die einzige Stelle; die Issue-Vorlage `.github/ISSUE_TEMPLATE/release.md` übernimmt sie. Ein Release wird erst veröffentlicht, wenn alles abgehakt ist und keine Blocker offen sind.

1. Release-Issue aus der Vorlage „Release“ angelegt.
2. CI auf `main` ist grün, auch die macOS-Matrix (macos-latest und macos-15), und `ReleaseNotes.md` und `ReleaseNotes.en.md` haben den freigegebenen Abschnitt `## X.Y.Z`.
3. Schnittstellen-Tests grün; Änderungen an `CompatibilityFixtures/`, Snapshots oder `public-interface.md` seit dem letzten Release gesichtet und die Versionsstelle danach gewählt.
4. Coverage geprüft: Die Job-Zusammenfassungen von `core-linux` und `app-macos` liegen auf oder über `scripts/ci/coverage-threshold.txt`, und jede neue Logikdatei unter 60 % ist begründet (siehe [coverage-baseline.md](coverage-baseline.md)).
5. Tag gepusht und das Environment `release` freigegeben.
6. Smoke-Test nach [smoke-test.md](smoke-test.md) mit der `.dmg` aus dem Entwurf durchgeführt: der Standardlauf immer, die Erweiterte Prüfung vor öffentlichen Releases und bei Änderungen an Onboarding, Berechtigung, Anmeldestart oder Einstellungen. Ergebnis im Release-Issue festgehalten (Version, Datum, macOS-Version, Befund).
   Vorher die Herkunftsnachweise prüfen: die Dateien des Entwurfs in einen leeren Ordner laden (`gh release download vX.Y.Z --dir <Ordner>`), und für jede `.dmg`, `.zip`, `.deb` und `.tar.gz` muss `gh attestation verify <Datei> --repo paulp143/Gesto --signer-workflow paulp143/Gesto/.github/workflows/release.yml --source-ref refs/tags/vX.Y.Z` bestehen. Die Nachweise kommen aus dem Job `attest` in `release.yml` und sind öffentlich, auch die von Testtags.
7. Erst danach den Entwurf veröffentlichen. Testreleases bleiben Entwürfe und werden gelöscht (siehe „Testreleases“).
8. Nach dem Veröffentlichen sofort den Homebrew-Tap aktualisieren (siehe „Homebrew-Tap aktualisieren“), dann das Release-Issue schließen. Entfällt bei Testreleases.

## Freigabe-Hürde in release.yml (#160)

Entschieden am 01.12.2026: **keine zusätzliche Hürde.** Der Job in `release.yml` nutzt das Environment `release` mit Pflicht-Prüfer und nur für Tags. Er hält vor der Nutzung der Signier-Secrets an, bis die Freigabe erteilt ist. Der Workflow legt außerdem nur einen Entwurf an. Veröffentlicht wird von Hand nach dem Smoke-Test. Eine zweite Freigabe vor dem Veröffentlichen brächte nichts zusätzlich.

## Testreleases

Ein **veröffentlichtes** Release wird `releases/latest` und löst bei allen Nutzern mit eingeschalteter Update-Prüfung einen Hinweis aus. Testreleases (z. B. `v0.0.1`) bleiben deshalb Entwürfe und werden danach mit `gh release delete vX.Y.Z --yes --cleanup-tag` gelöscht. Ein Testrelease braucht trotzdem einen Abschnitt `## X.Y.Z` in `ReleaseNotes.md` und in `ReleaseNotes.en.md`, sonst bricht der Release-Workflow ab. Dafür hängt der Testbranch am Ende beider Dateien einen Platzhalter an (`## X.Y.Z`, `### Behoben`, `- Testrelease, wird nicht veröffentlicht.` bzw. `### Fixed`, `- Test release, will not be published.`). Dieser Platzhalter wird nie nach `main` gemergt. Entwürfe ignorieren sowohl die GitHub-API als auch `ReleaseFeed`. Dasselbe gilt für die Update-Prüfung auf Linux (Phase 11a): Sie fragt dieselbe Stelle und zeigt für das `.deb` den Befehl `sudo apt install ./gesto_X.Y.Z_amd64.deb`, deshalb muss jedes veröffentlichte Release ein `.deb` mit diesem Namen enthalten (`publish-draft.sh --require-deb` stellt das sicher). Das `.deb` enthält jetzt auch `gesto-update`. Ohne `--cleanup-tag` bleibt der Tag stehen, und `--generate-notes` des nächsten Releases vergleicht gegen ihn.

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

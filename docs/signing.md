# Signierung mit dem festen Release-Zertifikat

Anleitung für Maintainer: Wie Gesto-Releases signiert werden, damit die Bedienungshilfen-Berechtigung bei Updates erhalten bleibt, und wie man das prüft.

Gesto hat keinen Apple-Developer-Account. Jedes Release wird mit **demselben selbstsignierten Zertifikat** signiert. Die App ist nicht notarisiert; beim ersten Start muss der Nutzer sie über „Trotzdem öffnen“ freigeben.

## Prinzip

macOS speichert die Bedienungshilfen-Berechtigung (TCC) nicht für die Datei, sondern für die **Designated Requirement (DR)** der App. Bei Gesto besteht sie aus dem Bundle-Identifier `com.gesto.app` und dem Hash des Zertifikats, mit dem die App signiert wurde.

- **Gleiches Zertifikat bei jedem Release** ⇒ gleiche DR ⇒ die Berechtigung bleibt nach einem Update erhalten.
- **Ad-hoc-Signatur** (ohne Zertifikat) ⇒ die DR ist ein `cdhash` und ändert sich mit jedem Build ⇒ die Berechtigung geht bei jedem Update verloren.

## Regel: Das Zertifikat wechselt nie

**Das Release-Zertifikat darf nie gewechselt werden.** Ein anderes Zertifikat ändert die DR, und jeder Nutzer verliert die Berechtigung einmal.

- Der SHA-1-Hash des Zertifikats steht in `scripts/release/signing-certificate.sha1`. Er ist öffentlich unbedenklich, denn er steckt in jeder Signatur.
- `scripts/release/import-certificate.sh` bricht ab, wenn das importierte Zertifikat ein anderes ist oder abgelaufen ist.
- `scripts/release/verify-signature.sh` prüft, dass die DR der fertigen App genau diesen Hash enthält.
- Das Zertifikat ist 20 Jahre gültig (7300 Tage). Der Import warnt 180 Tage vor dem Ablauf.

Das vorhandene lokale Entwicklungszertifikat (für Debug-Builds auf dem eigenen Mac) wird **nie** für Releases benutzt: Es enthält persönliche Daten im Namen und läuft früher ab.

## Zertifikat erzeugen

Einmalig, in der **Schlüsselbundverwaltung**:

1. Menü „Schlüsselbundverwaltung“ → „Zertifikatsassistent“ → „Zertifikat erstellen …“.
2. Name: `Gesto Release Signing`.
3. Identitätstyp: „Selbstsigniertes Root-Zertifikat“. Zertifikattyp: „Codesignatur“.
4. „Standardwerte überschreiben“ anhaken und im Verlauf einstellen:
   - Gültigkeitsdauer: **7300** Tage.
   - Schlüsselgröße: RSA 2048 Bit.
   - Erweiterte Schlüsselverwendung: „Codesignatur“.
   - E-Mail: leer lassen oder die GitHub-noreply-Adresse eintragen.
   - Ziel-Schlüsselbund: „Anmeldung“.

> **Warnung:** Name und E-Mail des Zertifikats stehen in jeder ausgelieferten App (`codesign -dv --verbose=4 Gesto.app`). Keine persönlichen Daten eintragen.

## SHA-1 festhalten

```bash
security find-identity -p codesigning
```

Die Zeile mit `Gesto Release Signing` enthält den 40-stelligen SHA-1-Hash. Das Zertifikat erscheint dort möglicherweise mit dem Vermerk, dass es nicht vertrauenswürdig ist. Das ist bei einem selbstsignierten Zertifikat erwartet.

Den Hash in eine Zeile schreiben und committen:

```bash
echo "<SHA-1-Hash>" > scripts/release/signing-certificate.sha1
```

## Als .p12 exportieren

1. In der Schlüsselbundverwaltung unter „Meine Zertifikate“ die Identität `Gesto Release Signing` wählen (Zertifikat **mit** privatem Schlüssel).
2. Rechtsklick → „Exportieren …“ → Format „Persönlicher Informationsaustausch (.p12)“.
3. Ein starkes, generiertes Passwort vergeben.

## Sicher aufbewahren

- Die .p12-Datei **und** ihr Passwort in den Passwortmanager legen.
- Zusätzlich zwei verschlüsselte Offline-Kopien (z. B. ein verschlüsseltes Disk-Image auf zwei USB-Sticks an getrennten Orten).
- Nie unverschlüsselt in einem Cloud-Ordner ablegen. `*.p12` ist in der `.gitignore`, die Datei gehört nie ins Repository.
- Danach die exportierte Datei vom Schreibtisch löschen.

Geht das Zertifikat verloren, gilt der Abschnitt „Verlust oder Kompromittierung“.

## GitHub-Secrets

Die Datei und das Passwort liegen nur als verschlüsselte Secrets auf GitHub, und zwar im Environment `release`, nicht auf Repository-Ebene:

```bash
base64 -i GestoReleaseSigning.p12 | gh secret set SIGNING_CERTIFICATE_P12_BASE64 --env release
gh secret set SIGNING_CERTIFICATE_PASSWORD --env release   # fragt interaktiv, nichts landet in der Shell-Historie
gh secret list --env release
```

Das Environment `release` hat einen Pflicht-Prüfer und ist nur für Tags `v*.*.*` freigegeben. In ihm liegen auch die Secrets des Linux-Schlüssels (`LINUX_SIGNING_KEY`, `LINUX_SIGNING_KEY_PASSPHRASE`, siehe [releasing.md](../dev-docs/releasing.md)). Nur die Jobs `build` und `sign-linux` in `release.yml` nutzen das Environment; sie halten an, bis die Freigabe erteilt ist, brechen außerhalb eines Tags ab (Schritt „Require a release tag“) und haben keine Schreibrechte.

## Lokal signieren

**Debug-Builds mit Xcode** (stabile Identität, damit die Berechtigung beim Entwickeln erhalten bleibt): `GestoMac/Signing.local.xcconfig` anlegen (git-ignoriert):

```text
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Gesto Release Signing
ENABLE_DEBUG_DYLIB = NO
```

`ENABLE_DEBUG_DYLIB = NO` ist nötig, weil ein selbstsigniertes Zertifikat keine Team-ID hat und die Hardened Runtime die `Gesto.debug.dylib` sonst beim Start ablehnt („different Team IDs“). Details stehen in `GestoMac/Signing.xcconfig`.

Debug-Builds haben den eigenen Bundle-Identifier `com.gesto.app.debug` und damit einen eigenen Eintrag unter Bedienungshilfen; Release-Builds bleiben bei `com.gesto.app`.

**Release-Build wie in der CI** (Skripte): Das Passwort wird nur im Speicher der Shell gehalten.

```bash
read -s SIGNING_CERTIFICATE_PASSWORD; export SIGNING_CERTIFICATE_PASSWORD
export SIGNING_CERTIFICATE_P12_BASE64=$(base64 -i GestoReleaseSigning.p12)
scripts/release/build-app.sh --version 0.0.1 --build 1
scripts/release/import-certificate.sh --keychain "$TMPDIR/gesto-test.keychain-db" \
    --expected-sha1-file scripts/release/signing-certificate.sha1
scripts/release/sign.sh --identity "$(tr -d '[:space:]' < scripts/release/signing-certificate.sha1)" \
    --keychain "$TMPDIR/gesto-test.keychain-db" build/release/Gesto.app
scripts/release/verify-signature.sh \
    --certificate-sha1-file scripts/release/signing-certificate.sha1 build/release/Gesto.app
scripts/release/remove-keychain.sh --keychain "$TMPDIR/gesto-test.keychain-db"
unset SIGNING_CERTIFICATE_PASSWORD SIGNING_CERTIFICATE_P12_BASE64
```

Der Schlüsselbundpfad muss absolut sein, der Name muss `gesto-*.keychain-db` lauten, und der Pfad darf nicht in einem Ordner `Library/Keychains` liegen oder `..` enthalten. Die Skripte lehnen alles andere ab, damit nie ein Schlüsselbund des Nutzers angelegt oder gelöscht wird.

## Prüfen

Die DR einer fertigen App anzeigen:

```bash
codesign -dr - Gesto.app
```

Erwartet ist eine Zeile `designated => …`, die `identifier "com.gesto.app"` und den SHA-1-Hash des Zertifikats (`H"…"`) enthält, aber **keinen** `cdhash`. Ein `cdhash` bedeutet eine Ad-hoc-Signatur; `codesign` schreibt eine solche berechnete Anforderung mit dem Präfix `# ` (`# designated => cdhash …`).

Zwei Builds vergleichen (zum Beispiel zwei Versionen aus den Releases):

```bash
scripts/release/check-designated-requirement.sh A/Gesto.app B/Gesto.app
```

Das Skript gibt beide DR aus und endet mit Exit-Code 0, wenn sie gleich sind, und mit 1, wenn sie sich unterscheiden oder eine App ad-hoc signiert ist.

## Test auf einem zweiten Mac (Update A → B)

Dieser Test ist der Beleg, dass die Berechtigung ein Update übersteht. Er läuft auf einem Mac, der Gesto noch nie gesehen hat:

1. Version A (ältere Test-Version) aus dem Release laden und nach „Programme“ kopieren.
2. Beim ersten Start „Trotzdem öffnen“ (Systemeinstellungen → Datenschutz & Sicherheit). Die Bedienungshilfen-Berechtigung erteilen und eine Geste testen.
3. Gesto beenden. Version B über Version A kopieren (Ersetzen) und starten.
4. Die Berechtigung muss weiter aktiv sein: Die Geste funktioniert ohne neue Abfrage.

Ergebnisse:

| Mac | macOS | Datum | A → B | Ergebnis |
|---|---|---|---|---|
| | | | | |

## Ablauf in der CI

`release.yml` läuft bei einem Tag `vX.Y.Z` oder manuell (`workflow_dispatch` auf einem Tag; auf einem Branch bricht er ab).

1. Job `build` (macOS, nur Leserechte, Environment `release` mit Freigabe): Version und Build-Nummer aus dem Tag (`version.sh`), universalen Release-Build bauen (`build-app.sh`), Debug-Code ausschließen (`check-release-binary.sh`).
2. Zertifikat aus den Secrets in einen **temporären Schlüsselbund** importieren (`import-certificate.sh`, Zufallspasswort); Pin und Ablauf werden geprüft.
3. App signieren (`sign.sh`) und prüfen (`verify-signature.sh`), Update-Archiv `Gesto-X.Y.Z.zip` packen (`make-zip.sh`) und prüfen (`verify-zip.sh`), .dmg bauen (`make-dmg.sh`), signieren, Prüfsummen schreiben (`checksum.sh`).
4. Den Schlüsselbund in jedem Fall wieder entfernen (`remove-keychain.sh`, Schritt mit `if: always()`).
5. Job `attest` (Ubuntu, ohne Environment und ohne Secrets): signierte Herkunftsnachweise für `.dmg`, `.zip`, `.deb` und das Linux-Archiv; ohne sie entsteht kein Entwurf.
6. Job `release` (Ubuntu, `contents: write`, **ohne** Signier-Secrets): Release als **Entwurf** anlegen (`publish-draft.sh`). Veröffentlicht wird von Hand.

`security import -P` zeigt das Passwort kurz in der Prozessliste der Einweg-VM des Runners. Das ist akzeptiert, weil die VM nach dem Lauf verworfen wird.

## Späterer Wechsel auf Developer ID und Notarisierung

Wird später ein Apple-Developer-Account angelegt, ändert sich die DR zu `anchor apple generic … certificate leaf[subject.OU] = <TEAM-ID>`. **Jeder Nutzer verliert die Bedienungshilfen-Berechtigung einmal.** Das muss in den Release-Notes stehen.

Anzupassen ist nur der Signierblock in `release.yml`:

- `sign.sh`: `--timestamp=none` durch `--timestamp` ersetzen (Notarisierung verlangt einen sicheren Zeitstempel).
- Neues Skript `scripts/release/notarize.sh` zwischen „Sign disk image“ und der Prüfsumme: `xcrun notarytool submit … --wait`, danach `xcrun stapler staple`.
- Neue Secrets für Developer ID und Notarisierung; die Pin-Datei durch den neuen Hash ersetzen.
- Danach wird auch der offizielle Homebrew-Cask möglich.

## Verlust oder Kompromittierung

Ein selbstsigniertes Zertifikat kann nicht widerrufen werden.

- **Verloren (alle Kopien):** Ein neues Zertifikat erzeugen. Die DR ändert sich, die Berechtigung geht einmal verloren. In den Release-Notes ankündigen.
- **Kompromittiert** (die .p12 oder das Passwort ist in fremde Hände geraten): Die Secrets sofort löschen, ein neues Zertifikat erzeugen und alle Nutzer in den Release-Notes und in der `SECURITY.md` darauf hinweisen. Wer die .p12 besitzt, kann Software signieren, die für macOS wie ein Gesto-Update aussieht.

### Seit dem In-App-Update (#190)

Gesto installiert ein Update selbst, wenn es mit dem Release-Zertifikat signiert ist (DR wie oben). Damit reicht ein gestohlener Schlüssel schneller bis zu den Nutzern: Ein Angreifer bräuchte zusätzlich nur Schreibzugriff auf die Releases dieses Repos, und das Update behält die Bedienungshilfen-Berechtigung.

- **Sofort bremsen:** Bei jedem veröffentlichten Release das Asset `Gesto-X.Y.Z.zip` löschen (`gh release delete-asset vX.Y.Z Gesto-X.Y.Z.zip --repo paulp143/Gesto --yes`). Ohne ZIP bietet jede installierte App nur noch „Download-Seite öffnen“ an; dafür braucht es keine neue App-Version.
- **Dann:** Secrets löschen, neues Zertifikat erzeugen (siehe oben), ein Release mit dem neuen Zertifikat **ohne** ZIP veröffentlichen und in den Release-Notes und der `SECURITY.md` erklären, dass dieses eine Update von Hand installiert werden muss und die Bedienungshilfen einmal neu erlaubt werden müssen. Ältere Versionen vertrauen weiter dem alten Schlüssel, bis sie ersetzt sind.
- **Repo-Zugriff kompromittiert, Schlüssel nicht:** Ein fremdes ZIP scheitert an der Signaturprüfung („Die Signatur des Updates passt nicht zu Gesto“). Trotzdem das ZIP löschen und den Zugriff klären.

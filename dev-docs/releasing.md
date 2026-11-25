# Ein Release veröffentlichen

Ablauf für einen neuen Release `vX.Y.Z` und die Pflege des Homebrew-Taps (Issue #135). Die Signierung und das Zertifikat stehen in [docs/signing.md](../docs/signing.md); das Zertifikat wechselt nie.

## Release erzeugen

1. Sicherstellen, dass `main` grün ist (CI) und die Version in der README und den Release-Notizen stimmt.
2. Tag setzen und pushen: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. Den Workflow „Release“ abwarten. Er baut die universelle App, signiert sie, erzeugt `Gesto-X.Y.Z.dmg` samt `Gesto-X.Y.Z.dmg.sha256` und legt einen Entwurf an.
4. Den Entwurf auf GitHub prüfen und die Abnahme nach [release-abnahme.md](release-abnahme.md) durchführen.
5. Erst danach veröffentlichen.

## Testreleases

Ein **veröffentlichtes** Release wird `releases/latest` und löst bei allen Nutzern mit eingeschalteter Update-Prüfung einen Hinweis aus. Testreleases (z. B. `v0.0.1`) bleiben deshalb Entwürfe und werden danach mit `gh release delete vX.Y.Z --yes --cleanup-tag` gelöscht. Entwürfe ignorieren sowohl die GitHub-API als auch `ReleaseFeed`. Ohne `--cleanup-tag` bleibt der Tag stehen, und `--generate-notes` des nächsten Releases vergleicht gegen ihn.

## Homebrew-Tap aktualisieren

Der Tap ist das öffentliche Repository `paulp143/homebrew-gesto` mit dem Ordner `Casks/`. Es wird von Hand gepflegt, damit nichts automatisch nach außen geht.

1. Prüfsumme des veröffentlichten Releases in einen frischen Ordner laden und mit der Release-Seite vergleichen:
   `dir=$(mktemp -d) && gh release download vX.Y.Z -p 'Gesto-X.Y.Z.dmg.sha256' -D "$dir"`
2. Cask schreiben:
   `scripts/release/make-cask.sh --version X.Y.Z --checksum-file "$dir/Gesto-X.Y.Z.dmg.sha256" --output ../homebrew-gesto/Casks/gesto.rb`
3. Im Tap committen und pushen: `git commit -am "Update gesto to X.Y.Z" && git push`.
4. Testen: `brew update && brew upgrade --cask gesto`.

## Einmalige Einrichtung des Taps

1. Öffentliches Repository `paulp143/homebrew-gesto` anlegen (das ist eine Ausgabe nach außen, vorher bestätigen).
2. Ordner `Casks/` anlegen und die erste `gesto.rb` wie oben mit `make-cask.sh` erzeugen.
3. In die README des Taps den Installationsbefehl schreiben: `brew install --cask paulp143/gesto/gesto`.
4. Nach dem ersten Release prüfen: `brew audit --cask --strict paulp143/gesto/gesto` und `brew style paulp143/gesto`.

Gesto ist nicht notarisiert, deshalb gilt auch bei Homebrew der Ablauf aus der Anleitung „First launch“. Der Cask weist in den Hinweisen (`caveats`) darauf hin.

## Offizieller Homebrew-Katalog

Der offizielle Katalog `homebrew/cask` verlangt nach Web-Quellen eine Gatekeeper-taugliche, also notarisierte App und setzt das ab 2026-09-01 durch. **Das ist unbestätigt.** Deshalb gibt es vorerst nur den eigenen Tap. Prüfen, bevor eine Aufnahme in den offiziellen Katalog versucht wird.

## Website prüfen

Die Seite liegt in `docs/` und wird über GitHub Pages ausgeliefert. Vor jeder Änderung an `docs/` läuft `scripts/tests/run-all.sh`:

- `test-site.sh` erlaubt in `docs/` nur eine feste Dateiliste, prüft das HTML mit einer Erlaubnisliste (`scripts/tests/site-html-check.py`: Tags, Attribute, Links, genau die erwartete Content-Security-Policy) und sperrt in `site.js` Netzwerk, Speicher, Codeauswertung und das Nachladen von Ressourcen.
- `test-site-recognizer.sh` und `test-site-tryout.sh` führen `site.js` mit JavaScriptCore (`osascript`, nur macOS) aus. Die Erkennung der Geste ist ein Port von `GestureRecognizer.swift`; die Konstanten und die aufgezeichneten Striche aus `GestoCore/Tests/GestoCoreTests/Fixtures/` werden verglichen.
- `test-first-launch-guide.sh` hält die Anleitung „First launch“ in README und Website textgleich.

Grenze: Pages setzt keine eigenen Antwort-Header. Die Content-Security-Policy steht deshalb in einem `<meta>`-Tag und kann `frame-ancestors` nicht ausdrücken, die Seite lässt sich also von anderen Seiten einbetten. Auf der Seite gibt es nichts, das einen Zustand ändert; das Risiko beschränkt sich auf eine täuschend ähnliche Einbettung des Download-Knopfs.

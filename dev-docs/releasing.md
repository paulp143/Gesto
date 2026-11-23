# Ein Release veröffentlichen

Ablauf für einen neuen Release `vX.Y.Z` und die Pflege des Homebrew-Taps (Issue #135). Die Signierung und das Zertifikat stehen in [docs/signing.md](../docs/signing.md); das Zertifikat wechselt nie.

## Release erzeugen

1. Sicherstellen, dass `main` grün ist (CI) und die Version in der README und den Release-Notizen stimmt.
2. Tag setzen und pushen: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. Den Workflow „Release“ abwarten. Er baut die universelle App, signiert sie, erzeugt `Gesto-X.Y.Z.dmg` samt `Gesto-X.Y.Z.dmg.sha256` und legt einen Entwurf an.
4. Den Entwurf auf GitHub prüfen und veröffentlichen.

## Homebrew-Tap aktualisieren

Der Tap ist das öffentliche Repository `paulp143/homebrew-gesto` mit dem Ordner `Casks/`. Es wird von Hand gepflegt, damit nichts automatisch nach außen geht.

1. Prüfsumme des veröffentlichten Releases laden:
   `gh release download vX.Y.Z -p 'Gesto-X.Y.Z.dmg.sha256' -D /tmp/gesto-release`
2. Cask schreiben:
   `scripts/release/make-cask.sh --version X.Y.Z --checksum-file /tmp/gesto-release/Gesto-X.Y.Z.dmg.sha256 --output ../homebrew-gesto/Casks/gesto.rb`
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

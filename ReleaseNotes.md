# Neuerungen in Gesto

## 1.8.0

### Neu
- (nur macOS) Sie können einen zweiten Auslöser festlegen, zum Beispiel für das Trackpad. Beide Auslöser sind gleichzeitig aktiv und lösen dieselben Gesten aus. Er ist standardmäßig aus und steht unter Allgemein › Gesten
- (nur macOS) Neuer Auslöser „⌃⌥ halten“: Tasten halten, einen Finger oder die Maus bewegen, loslassen. Ein Klick ist nicht nötig

### Behoben
- (nur macOS) Ein Tastenkürzel wie ⌃⌥← bricht den Strich eines Zusatztasten-Auslösers jetzt ab und erreicht die App, statt eine Geste auszulösen

## 1.7.0

### Neu
- (nur macOS) Safari, Chrome und Firefox haben jetzt Browser-Gesten und ein Funktionsmenü, wie bisher schon Brave
- (nur Linux) Chrome hat jetzt Browser-Gesten und ein Funktionsmenü, Firefox hat ein Funktionsmenü
- Im Tab Apps stehen die Browser in einer eigenen Gruppe „Browser“. Sie ist zu, bis Sie sie öffnen oder einen Browser auswählen
- Eigene App-Profile lassen sich mit dem Schalter „Als Browser behandeln“ wie ein Browser einrichten. Ihre eigenen Gesten haben Vorrang, und das Profil bleibt umbenennbar und löschbar
- (nur macOS) Neue Gesten legen Sie in einem einzigen Dialog an: Geste zeichnen oder mit Pfeilknöpfen bauen, dann eine Aktion wählen oder ein Tastenkürzel aufnehmen. Eine belegte Geste lässt sich dort ersetzen

### Verbessert
- (nur macOS) Im Tab Apps erscheinen mitgelieferte Profile nur, wenn die App installiert ist oder das Profil geändert wurde
- In Safari, Chrome und Firefox wechseln ↑← und ↑→ jetzt den Tab, statt Rückgängig und Wiederholen auszuführen. In Safari lädt ←↑ außerdem die Seite neu, statt umzubenennen
- Ein eigenes Profil für Safari, Chrome oder Firefox, das Sie vorher angelegt haben, bleibt erhalten: Ihre Gesten gelten zuerst, freie Gesten füllt das mitgelieferte Profil
- Die Farbe der Linie wählen Sie jetzt direkt, ohne vorher die Akzentfarbe abzuschalten. Breite und Farbe lassen sich getrennt zurücksetzen
- (nur macOS) Solange die Bestätigung beim Beenden eingeschaltet ist, lässt sich ihre Geste mit keiner anderen Aktion belegen, auch nicht in App-Profilen
- (nur macOS) Die aufklappbaren Bereiche im Tab Apps, unter „Darstellung › Linie › Erweitert“ und unter „Details“ im Tab Über Gesto öffnen sich auch, wenn Sie auf die Überschrift klicken, nicht nur auf den Pfeil
- Chrome und Firefox sind noch nicht getestet, weder auf dem Mac noch unter Linux. Brave und Safari sind auf dem Mac geprüft

### Behoben
- (nur macOS) Im Tab Such-Menü war der letzte Eintrag abgeschnitten, ebenso Einträge langer Listen im Tab Gesperrt

## 1.6.0

### Verbessert
- (nur macOS) Die Statistik zählt keine Websites mehr. Bereits gespeicherte Domains löscht Gesto beim nächsten Start, die Zählungen bleiben erhalten
- (nur macOS) Der Browser-Titel in Gesto Wrapped zählt jetzt alle Gesten in Safari, Chrome und Brave

### Behoben
- Beim langen Kritzeln zog sich die Linie zusammen und wurde eckig. Kehren und Ecken bleiben jetzt deutlich länger erhalten
- In engen Drehungen verschwand der Pfeil kurz oder veränderte die Linie. Er liegt jetzt auf der Linie und dreht sich mit
- (nur Linux) Mit der GNOME-Erweiterung verschwand bei langen Strichen der Anfang der Linie. Die Korrekturen wirken dort erst, nachdem Sie sich einmal ab- und wieder angemeldet haben

## 1.5.0

### Neu
- (nur Linux) Neue Gesten legen Sie jetzt in den Einstellungen an: im Tab Gesten und in jedem App-Profil über „Geste hinzufügen“, mit einer Aktion oder einer eigenen Tastenkombination
- (nur Linux) Gesten lassen sich im Dialog mit der Maus zeichnen, mit jeder Maustaste
- (nur Linux) App-Profile bearbeiten, zurücksetzen und löschen Sie im Tab Apps. Ein neues Profil entsteht über „App hinzufügen“ aus den installierten Programmen, unter X11 auch aus den offenen Fenstern
- (nur Linux) Die Linie zeigt an ihrer Spitze einen Pfeil und kann leuchten. Der Pfeil ist eingeschaltet, das Leuchten aus; beides finden Sie unter Darstellung › Linie › Erweitert. Das Leuchten braucht spürbar mehr Rechenzeit. Mit der GNOME-Erweiterung erscheint der Pfeil erst, nachdem Sie sich einmal ab- und wieder angemeldet haben

### Verbessert
- (nur Linux) Die Tabs der Einstellungen stehen wie auf dem Mac, der Tab „Websites“ heißt jetzt „Gesperrt“
- (nur Linux) Entfernte Standardgesten bleiben in der Liste und lassen sich wiederherstellen
- (nur Linux) Solange ein Dialog der Einstellungen offen ist, löst der Auslöser keine Gesten aus

### Behoben
- (nur Linux) Wer eine Standardgeste geändert und die neue Zeile zurückgesetzt hat, verlor die Aktion, ohne sie noch zu sehen
- (nur Linux) Auf kleinen Bildschirmen wurde das Einstellungsfenster unten abgeschnitten

## 1.4.0

### Neu
- Gesto unterstützt jetzt Wayland mit GNOME 46, zum Beispiel Zorin OS 18. Schalten Sie dafür unter Allgemein › GNOME-Erweiterung die mitgelieferte Erweiterung ein und melden Sie sich einmal ab und wieder an (nur Linux)
- Mit der Erweiterung wirken unter Wayland App-Profile, HUD, Linie, Hilfeleiste, Funktionsmenü und Such-Menü wie unter X11. Ohne sie bleibt es beim Rechtsklick-Ziehen mit denselben Gesten in allen Apps (nur Linux)
- Auch eigene Auslöser gehen unter Wayland: eine Maustaste mit Zusatztasten, eine einzelne Taste und Zusatztasten allein. Auslöser mit der Super-Taste gibt es dort noch nicht (nur Linux)
- Das Such-Menü liest unter Wayland nur markierten Text und nie die Zwischenablage. Der Text bleibt auf Ihrem Gerät, bis Sie eine Websuche anklicken (nur Linux)
- Gesten lassen sich jetzt auch unter Linux auf einzelnen Websites abschalten: im neuen Tab „Websites“, unter X11 und unter Wayland mit GNOME. Erkannt werden Chromium-Browser, getestet ist Brave. Standardmäßig ist das aus (nur Linux)
- Für die Website-Sperre braucht Gesto die Bedienungshilfen des Desktops. Sind sie aus, fragt Gesto vorher und schaltet sie beim Ausschalten der Sperre wieder aus. Gelesen werden nur Host und Pfad der Seite, gespeichert wird davon nichts. Danach müssen Sie den Browser einmal neu starten (nur Linux)

### Verbessert
- Mit einer Taste als Auslöser wird jede Aktion ausgeführt, wenn Sie die Zusatztaste gedrückt halten und mehrere Gesten nacheinander zeichnen (nur Linux)

### Behoben
- Mit einer Taste oder Zusatztasten als Auslöser kam die Aktion erst bei der nächsten Mausbewegung, wenn die Maus beim Loslassen ruhte (nur Linux)
- Mit einer Taste oder Zusatztasten als Auslöser fehlten HUD und Linie (nur Linux)
- Wurde Gesto mitten in einer Geste pausiert, blieben HUD und Linie stehen (nur Linux)

## 1.3.0

### Neu
- Die Geste ↓→↓ öffnet am Mauszeiger ein Menü mit Funktionen der vordersten App, zum Beispiel „Antworten“ in Mail oder „Neuer Ordner“ im Finder. Abschalten lässt es sich im Tab Gesten
- Mail, Finder, VS Code und Brave bringen Menüeinträge mit Symbolen mit. Für andere Apps mit Profil zeigt das Menü die Tastenkürzel des Profils

## 1.2.0

### Verbessert
- Das Tutorial beginnt mit dem Pfeil nach rechts. Die Übung „beliebige Geste“ entfällt (nur macOS)
- Im Tutorial zeigen der Übungskreis und die Checkliste jede Geste als Symbol, so wie die Anzeige während einer Geste, statt als Pfeiltext (nur macOS)

## 1.1.1

### Verbessert
- Der Toleranz-Regler rastet beim Ziehen leicht auf „niedrig“, „mittel“ und „hoch“ ein und gibt dabei auf dem Trackpad einen Klick. So lässt sich der Standardwert 20 leichter treffen. Dazwischen lässt sich der Regler weiter frei ziehen, und das Feld daneben setzt jeden Wert (nur macOS)

### Behoben
- Unter Darstellung › Erkennung saß der Toleranz-Regler nur in der rechten Hälfte der Zeile, sodass „niedrig“, „mittel“ und „hoch“ nicht darunter passten. Der Regler füllt jetzt die ganze Breite (nur macOS)

## 1.1.0

### Neu
- Die Spur zeigt an ihrer Spitze einen Pfeil in der Linienfarbe, der der Bewegung folgt. So sehen Sie schon beim Zeichnen, in welche Richtung die Geste geht (nur macOS)
- Die Spur kann mit einem weichen Schein leuchten; einschalten unter Darstellung › Linie › Erweitert (nur macOS)
- Unter Darstellung › Linie › Erweitert lassen sich Leuchten und Pfeil ein- und ausschalten und die Pfeilgröße einstellen (nur macOS)

### Verbessert
- Die Anzeige während einer Geste zeigt kurze Gesten als Symbol mit dem Aktionsnamen daneben. „Erst hoch, dann links“ liest sich damit nicht mehr wie „links und hoch“ (nur macOS)

## 1.0.1

### Behoben
- Das Such-Menü liest markierten Text jetzt auch in Brave und anderen Chromium-Browsern sowie in Electron-Apps wie Obsidian, Claude und VS Code. Dafür schaltet Gesto die Bedienungshilfen dieser Apps ein, sobald Sie sie öffnen, solange das Such-Menü benutzbar ist. Das gilt bis zum Beenden der App (nur macOS)
- Nebenwirkungen dieser Umstellung: VS Code kann „Screen Reader Optimized“ anzeigen. Das lässt sich in den VS-Code-Einstellungen abschalten, indem Sie „editor.accessibilitySupport“ auf „off“ setzen. Fenster-Manager verschieben und skalieren Fenster von Brave und Chrome möglicherweise langsamer oder ohne Animation (nur macOS)
- Kann Gesto ein Eingabefeld nicht eindeutig einordnen, behandelt es das Feld wie ein Passwortfeld und liest die Markierung nicht. Passwortfelder erscheinen weiterhin nirgends im Protokoll (nur macOS)

## 1.0.0

### Verbessert
- Gesto 1.0: Profile, Einstellungen und die Standardgesten gelten ab jetzt als stabil. Eine Änderung, die bestehende Belegungen bricht, kommt nur noch mit einer neuen Hauptversion

## 0.7.0

### Neu
- Gesto gibt es jetzt auf Englisch. Standardmäßig folgt die Sprache dem System: Deutsch bei deutscher Systemsprache, sonst Englisch. Unter Allgemein › Sprache lässt sie sich auf „Deutsch“ oder „English“ festlegen. Die Änderung gilt nach einem Neustart von Gesto, ein Knopf startet es gleich neu (macOS und Linux)
- Die Neuerungen erscheinen in der Sprache der Oberfläche (macOS und Linux)
- Gesto Wrapped bleibt in beiden Sprachen englisch (nur macOS)

## 0.6.0

### Neu
- Eigener Auslöser für Gesten: In Allgemein › Gesten › Auslöser wählen Sie „Eigener Auslöser …“ und drücken die gewünschte Taste. Möglich sind eine Maustaste (auch die Seitentasten), eine Maustaste mit Zusatztasten, eine einzelne Taste wie F13 und eine Kombination aus Zusatztasten allein (macOS und Linux)
- Eigene Auslöser warnen, wenn sie einer Systemfunktion ähneln, etwa ⌃ + Linksklick auf dem Mac oder Alt + Linksklick unter Linux. Gewählt werden kann trotzdem
- Unter Linux (X11) gibt es jetzt auch den Mittelklick, ⌥, ⌃ oder ⇧ mit Linksklick und alle eigenen Auslöser. Unter Wayland bleibt es beim Rechtsklick-Ziehen, und Gesto sagt das

### Verbessert
- Tutorial und Hinweise nennen den gewählten Auslöser

## 0.5.0

### Neu
- Profil für Apple Mail mit acht Gesten, nur Tastenkürzel: ←↑ ruft neue Nachrichten ab, →↑ schreibt eine neue Nachricht, ←↓ und →↓ antworten, ↓← leitet weiter, ↑←↓ archiviert, ↓→↑ legt die Nachricht ohne Rückfrage in den Papierkorb (der Papierkorb wird nicht geleert) und ↓←↓ markiert als gelesen oder ungelesen (nur macOS)
- Der Auslöser für Gesten ist in Allgemein wählbar: Rechtsklick ziehen (Standard), Mittelklick ziehen oder ⌥, ⌃ oder ⇧ mit Linksklick ziehen. Ein Klick ohne Geste wird mit dem gewählten Auslöser nachgespielt (nur macOS)

### Verbessert
- Tastenkürzel in Profilen und eigenen Kürzeln können ⌘⌫ und ⌃⌫ nutzen

## 0.4.0

### Neu
- Gesto Wrapped: ein Rückblick auf Ihre Gesten im Jahr, nur auf Ihrem Mac. Im Statusmenü erscheint „Your 2027 Wrapped“, sobald es Daten für das Jahr gibt. Das Wrapped zeigt Ihre Top-Gesten, die gesparte Zeit, Ihre meistgenutzten Apps, eine Monatsübersicht, einen Titel für Ihren Gesten-Stil und Tipps für Gesten, die Sie nie benutzt haben. Die Zusammenfassung lässt sich als Bild speichern (nur macOS)
- Am 1. Dezember erinnert eine Mitteilung an Ihr Gesto Wrapped. Die Erlaubnis dafür fragt Gesto ab November einmal (nur macOS)

## 0.3.0

### Neu
- Gesto startet jetzt ohne Terminal: über den neuen Eintrag „Gesto“ im Anwendungsmenü oder mit „Starten“ unter Einstellungen › Allgemein, wo jetzt auch steht, ob Gesto läuft (nur Linux)

## 0.2.0

### Neu
- Neuerungen in der App: Nach einem Update zeigt Gesto die Neuerungen einmal an. Im Tab „Über Gesto“ öffnet „Neuerungen“ den gesamten Verlauf (macOS und Linux)

## 0.1.2

### Neu
- Neuer Tab „Über Gesto“ mit Version, Links zu Fehlermeldung, Sicherheitsmeldung und Projektseite sowie einem kurzen Datenschutzhinweis

## 0.1.1

### Behoben
- Nach „Installieren und neu starten“ hängt Gesto bei einem Update nicht mehr. Wer von v0.0.8 bis v0.1.0 aktualisiert, wählt einmal „Beenden“ im Statusmenü; danach startet die neue Version von selbst (nur macOS)

## 0.1.0

### Neu
- Das Such-Menü für markierten Text gibt es jetzt auch unter Linux (X11)

## 0.0.9

### Neu
- Such-Menü für markierten Text: Eine Geste öffnet ein Menü mit Suchmaschinen, Dateien und Spotlight (nur macOS)

### Behoben
- Das Such-Menü führt im Zweifel nichts aus, sondern bricht ab (nur macOS)

## 0.0.8

### Neu
- Lokale Statistik für Gesto Wrapped: Gesto zählt auf Ihrem Mac, welche Geste in welcher App welche Aktion auslöst. Es speichert keine Uhrzeiten und keine Adressen, und nichts verlässt den Mac. Solange Websites unter „Gesperrt“ stehen, zählt Gesto zusätzlich die Domain der Seite. Die Zählung ist standardmäßig an und lässt sich unter Allgemein › Statistik abschalten und löschen (nur macOS)

## 0.0.7

### Neu
- Gesto prüft unter Linux auf neue Versionen. Bei einer Installation im Home-Ordner lässt sich das Update direkt in den Einstellungen installieren; das .deb-Paket zeigt nur den Hinweis zum Update mit apt (nur Linux)

## 0.0.6

### Behoben
- Die Homebrew-Installation (Cask) ist korrigiert (nur macOS)

## 0.0.5

### Neu
- Updates lassen sich in der App installieren: Gesto lädt die neue Version erst, wenn Sie „Jetzt installieren“ drücken (nur macOS)

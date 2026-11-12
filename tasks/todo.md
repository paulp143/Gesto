# Todo: Gesto – Live-Rückmeldung beim Zeichnen (Spur + Richtungsanzeige)

Branch `feat/gesture-trail-overlay` (von `origin/feat/4-macos-layer`). Vor dem ersten Commit: `git config user.email` = noreply-Adresse. `GestoMac/Signing.xcconfig` nicht committen.

- [x] Task 1: Live-Zugriffe im GestureRecognizer
- [x] Task 2: StrokeFeedback-Typen und handleWithFeedback
- [x] Task 3: StrokeTrail-Puffer
- [x] Task 4: Presenter-Naht im MacGestureEventTap
- [x] Task 5: OneShotTimer und GestureFeedbackController
- [x] Task 6: OverlayGeometry
- [x] Task 7: OverlayPanel und AppKitGestureFeedbackSurface
- [x] Task 8: Verdrahtung im AppDelegate
- [x] Task 9: Doku
- [x] Task 10: Abschlussprüfung und manueller Test auf echtem Mac

- [x] Automatische Prüfungen grün (Core 217, Mac 149, ASan, Release ohne Warnungen)
- [ ] Manuell M1–M8 am signierten Build (Nutzer)

- [x] Nachtrag: Aktionsname nach den Pfeilen in der unteren Anzeige (live und am Ende der Geste), "(aus)" bei abgeschalteter Aktion. Ersetzt die im Plan ausgeschlossene Aktionsanzeige.

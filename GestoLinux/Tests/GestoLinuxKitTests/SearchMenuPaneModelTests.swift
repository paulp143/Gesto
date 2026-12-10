import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("SearchMenuPaneModel (issue #230)")
struct SearchMenuPaneModelTests {
    private static func titles(_ settings: GestoSettings) -> [String] {
        SearchMenuPaneModel.rows(settings).map(\.title)
    }

    @Test func rowsHideSpotlightAndShowFinderAsFiles() {
        let rows = SearchMenuPaneModel.rows(.default)
        #expect(!rows.map(\.title).contains("Spotlight"))
        #expect(!rows.map(\.id).contains("spotlight"))
        #expect(rows.count == SearchMenuEntry.defaults.count - 1)
        let files = rows.last
        #expect(files?.id == "finder")
        #expect(files?.title == "Dateien")
        #expect(files?.isFixed == true)
        #expect(files?.subtitle == nil)
        #expect(rows.first?.title == "Google")
        #expect(rows.first?.subtitle == "https://www.google.com/search?q=%s")
        #expect(rows.first?.isFixed == false)
    }

    @Test func canMoveFlagsAreFalseAtTheEdges() {
        let rows = SearchMenuPaneModel.rows(.default)
        #expect(rows.first?.canMoveUp == false)
        #expect(rows.first?.canMoveDown == true)
        #expect(rows.last?.canMoveUp == true)
        #expect(rows.last?.canMoveDown == false)
        #expect(rows.dropFirst().dropLast().allSatisfy { $0.canMoveUp && $0.canMoveDown })
    }

    @Test func disabledRowsStayInTheListWithTheirState() {
        var settings = GestoSettings.default
        settings.setSearchMenuEntry(id: "google", enabled: false)
        let rows = SearchMenuPaneModel.rows(settings)
        #expect(rows.first?.title == "Google")
        #expect(rows.first?.isEnabled == false)
    }

    @Test func moveJumpsOverTheHiddenSpotlightInBothDirections() {
        // Full list: google … brave, spotlight, finder. Put Spotlight between two visible rows.
        var settings = GestoSettings.default
        settings.moveSearchMenuEntry(id: "spotlight", by: -3)
        let full = settings.searchMenuEntries.map(\.id)
        let spotlight = full.firstIndex(of: "spotlight")!
        let before = full[spotlight - 1]
        let after = full[spotlight + 1]

        var down = settings
        SearchMenuPaneModel.move(&down, id: before, by: 1)
        let downVisible = SearchMenuPaneModel.rows(down).map(\.id)
        let originalVisible = SearchMenuPaneModel.rows(settings).map(\.id)
        let a = originalVisible.firstIndex(of: before)!
        #expect(downVisible[a + 1] == before)
        #expect(downVisible[a] == after)

        var up = settings
        SearchMenuPaneModel.move(&up, id: after, by: -1)
        let upVisible = SearchMenuPaneModel.rows(up).map(\.id)
        let b = originalVisible.firstIndex(of: after)!
        #expect(upVisible[b - 1] == after)
        #expect(upVisible[b] == before)
        // Spotlight is still in the stored list.
        #expect(up.searchMenuEntries.contains { $0.id == "spotlight" })
        #expect(down.searchMenuEntries.contains { $0.id == "spotlight" })
    }

    @Test func moveByOneIsOneVisiblePlaceAndClampsAtTheEdges() {
        var settings = GestoSettings.default
        let original = SearchMenuPaneModel.rows(settings).map(\.id)
        SearchMenuPaneModel.move(&settings, id: "google", by: 1)
        #expect(SearchMenuPaneModel.rows(settings).map(\.id).prefix(2) == [original[1], original[0]])
        var top = GestoSettings.default
        SearchMenuPaneModel.move(&top, id: "google", by: -1)
        #expect(top == .default)
        var bottom = GestoSettings.default
        SearchMenuPaneModel.move(&bottom, id: "finder", by: 1)
        #expect(bottom == .default)
        var unknown = GestoSettings.default
        SearchMenuPaneModel.move(&unknown, id: "nope", by: 1)
        SearchMenuPaneModel.move(&unknown, id: "spotlight", by: 1)
        #expect(unknown == .default)
    }

    @Test func canAddIsFalseAtTheCoreMaximum() {
        var settings = GestoSettings.default
        var index = 0
        while SearchMenuPaneModel.canAdd(settings) {
            #expect(settings.addSearchWebEntry(name: "E\(index)", urlTemplate: "https://example.com/?q=%s", id: "e\(index)") == .done)
            index += 1
        }
        #expect(settings.searchMenuEntries.count == SearchMenuEntry.maximumCount)
        #expect(SearchMenuPaneModel.canAdd(.default))
        #expect(SearchMenuPaneModel.maximumWebEngines == SearchMenuEntry.maximumCount - 2)
        #expect(SearchMenuPaneModel.listFullMessage == "Es sind höchstens 14 Suchmaschinen möglich.")
    }

    @Test func errorMessagesEqualTheMacLiterals() {
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.emptyName) == "Bitte einen Namen eingeben.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.nameTooLong) == "Der Name darf höchstens 40 Zeichen lang sein.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.emptyURL) == "Bitte eine Adresse eingeben.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.urlTooLong) == "Die Adresse ist zu lang.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.missingPlaceholder)
            == "Die Adresse braucht %s an der Stelle des Suchbegriffs.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.invalidURL) == "Die Adresse ist ungültig.")
        #expect(SearchMenuPaneModel.message(for: SearchEngineInputError.unsupportedScheme)
            == "Nur http- und https-Adressen sind erlaubt.")
    }

    @Test func changeMessages() {
        #expect(SearchMenuPaneModel.message(for: SearchEntryChange.done) == nil)
        #expect(SearchMenuPaneModel.message(for: SearchEntryChange.rejected(.emptyURL)) == "Bitte eine Adresse eingeben.")
        #expect(SearchMenuPaneModel.message(for: SearchEntryChange.listFull)
            == "Es sind höchstens 14 Suchmaschinen möglich.")
        #expect(SearchMenuPaneModel.message(for: SearchEntryChange.notFound) == "Der Eintrag ist nicht mehr vorhanden.")
        #expect(SearchMenuPaneModel.saveFailedMessage == "Die Einstellungen konnten nicht gespeichert werden.")
    }

    @Test func introCoversDisabledUnboundAndBound() {
        var settings = GestoSettings.default
        #expect(SearchMenuPaneModel.intro(settings, defaults: LinuxActionMap.defaults)
            == "Zeichne ↓→, während Text markiert ist, und wähle eine Suche.")

        settings.setAction(.searchMenu, enabled: false)
        #expect(SearchMenuPaneModel.intro(settings, defaults: LinuxActionMap.defaults)
            == "„Such-Menü öffnen“ ist unter „Gesten“ deaktiviert.")

        var unbound = GestoSettings.default
        unbound.setGlobalBinding(nil, for: Gesture(.down, .right), defaults: LinuxActionMap.defaults)
        #expect(SearchMenuPaneModel.intro(unbound, defaults: LinuxActionMap.defaults)
            == "Dem Such-Menü ist keine Geste zugeordnet. Lege sie unter „Gesten“ fest.")
    }

    @Test func staticTexts() {
        #expect(SearchMenuPaneModel.tabTitle == "Such-Menü")
        #expect(SearchMenuPaneModel.addTitle == "Suchmaschine hinzufügen")
        #expect(SearchMenuPaneModel.editTitle == "Suchmaschine bearbeiten")
        #expect(SearchMenuPaneModel.namePlaceholder == "Name")
        #expect(SearchMenuPaneModel.urlPlaceholder == "https://example.com/search?q=%s")
        #expect(SearchMenuPaneModel.resetTitle == "Standard wiederherstellen")
        #expect(SearchMenuPaneModel.resetMessage == "Eigene Suchmaschinen werden entfernt.")
        #expect(SearchMenuPaneModel.footer == "Gesto liest den zuletzt markierten Text (primäre Auswahl von X11) und nutzt nie die Zwischenablage. Ist nichts mehr markiert, kann noch der zuletzt markierte Text erscheinen. Gespeichert werden nur diese Einträge, nie der gesuchte Text. „Dateien“ öffnet ein neues Fenster der Dateiverwaltung und tippt den Text in dessen Suche.")
    }

    @Test func isModifiedAfterAToggle() {
        var settings = GestoSettings.default
        #expect(!SearchMenuPaneModel.isModified(settings))
        settings.setSearchMenuEntry(id: "google", enabled: false)
        #expect(SearchMenuPaneModel.isModified(settings))
        ResettableSetting.searchMenu.reset(in: &settings)
        #expect(!SearchMenuPaneModel.isModified(settings))
    }
}

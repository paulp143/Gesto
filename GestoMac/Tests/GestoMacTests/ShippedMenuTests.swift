import Foundation
import GestoCore
import Testing

/// Guards the default menu that ships in the app bundle: a broken file would leave the menu
/// empty at launch with only a log line, so it must fail here first.
@Suite("Shipped menu")
struct ShippedMenuTests {
    /// `Menus/default.json` at the repository root, located from this file (`GestoMac/Tests/GestoMacTests`).
    static var menuFileURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Menus")
            .appendingPathComponent("default.json")
    }

    private static func load() -> MenuLoadResult {
        let storage = MenuFileStorage(bundledFileURL: menuFileURL, userFileURL: nil)
        return MenuLoader.load(bundled: storage.loadBundledFile(), user: nil)
    }

    private func submenu(_ direction: MenuDirection, in layout: MenuLayout) -> MenuSubmenu? {
        if case .submenu(let submenu)? = layout.root[direction] { return submenu }
        return nil
    }

    @Test func fileExists() {
        #expect(FileManager.default.fileExists(atPath: Self.menuFileURL.path))
    }

    @Test func loadsWithoutErrors() {
        let result = Self.load()
        #expect(result.errors.isEmpty, "\(result.errors)")
        #expect(result.source == .bundled)
    }

    @Test func mainDirectionsAreTheFourGroupsAndDiagonalsAreGaps() {
        let layout = Self.load().layout
        #expect(submenu(.up, in: layout)?.title == "File")
        #expect(submenu(.right, in: layout)?.title == "Edit")
        #expect(submenu(.down, in: layout)?.title == "View")
        #expect(submenu(.left, in: layout)?.title == "System")
        for diagonal in MenuDirection.allCases where diagonal.isDiagonal {
            #expect(layout.root[diagonal] == nil, "\(diagonal)")
        }
    }

    private func allEntries(_ layout: MenuLayout) -> [MenuEntry] {
        var entries: [MenuEntry] = []
        for direction in MenuDirection.allCases {
            switch layout.root[direction] {
            case .entry(let entry)?:
                entries.append(entry)
            case .submenu(let submenu)?:
                entries += MenuDirection.allCases.compactMap { submenu.entries[$0] }
            case nil:
                break
            }
        }
        return entries
    }

    @Test func systemGroupContainsEverySystemFunctionExactlyOnce() throws {
        let layout = Self.load().layout
        let system = try #require(submenu(.left, in: layout))
        let functions = MenuDirection.allCases.compactMap { system.entries[$0] }.compactMap { entry -> SystemFunction? in
            if case .system(let function) = entry.action { return function }
            return nil
        }
        #expect(functions.sorted { $0.rawValue < $1.rawValue } == SystemFunction.allCases.sorted { $0.rawValue < $1.rawValue })
    }

    @Test func noEntryClosesWindowsOrOpensTheMenu() {
        for entry in allEntries(Self.load().layout) {
            #expect(entry.action != .bound(.builtIn(.closeWindow)))
            #expect(entry.action != .bound(.builtIn(.openAppMenu)))
        }
    }

    @Test func everyCustomShortcutUsesCommandOrControl() {
        for entry in allEntries(Self.load().layout) {
            guard case .bound(.custom(let custom)) = entry.action else { continue }
            #expect(!custom.keys.modifiers.isDisjoint(with: [.command, .control]), "\(custom.title)")
        }
    }

    @Test func everyShortcutAndSubmenuHasATitle() {
        let layout = Self.load().layout
        for direction in MenuDirection.allCases {
            if case .submenu(let submenu)? = layout.root[direction] {
                #expect(!submenu.title.isEmpty)
            }
        }
        for entry in allEntries(layout) {
            if case .bound(.custom) = entry.action { #expect(entry.title != nil) }
        }
    }
}

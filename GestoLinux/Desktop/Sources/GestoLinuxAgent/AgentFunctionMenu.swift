#if os(Linux)
import CGestoGtk
import Glibc
import GestoAgentProtocol

/// The function menu in the agent (issue #318): shows the rows the daemon sent and reports the chosen row.
/// The agent never sees a shortcut: the daemon keeps the keys and checks the source window.
///
/// Everything runs on the GLib main thread, like `AgentSearchMenu`. The choice is sent from `release`, which the C
/// layer calls after the popover is destroyed, so the GTK grab is gone before the daemon types the shortcut.
final class AgentFunctionMenu {
    private let isAvailable: Bool
    private let send: (AgentToDaemon) -> Void

    /// `isAvailable` is false without X11; every call then does nothing.
    init(isAvailable: Bool, send: @escaping (AgentToDaemon) -> Void) {
        self.isAvailable = isAvailable
        self.send = send
    }

    /// Shows the menu with `items` at the pointer. An open menu (also the search menu) is closed first.
    func open(id: Int, items: [FunctionMenuItem]) {
        guard isAvailable, !items.isEmpty else { return }
        var icons: [UnsafeMutablePointer<CChar>?] = items.map { strdup($0.iconName) }
        var titles: [UnsafeMutablePointer<CChar>?] = items.map { strdup($0.title) }
        var labels: [UnsafeMutablePointer<CChar>?] = items.map { strdup($0.shortcutLabel) }
        defer {
            for pointer in icons + titles + labels { free(pointer) }
        }
        // A failed `strdup` leaves a nil entry (the defer frees the others): the menu is not shown then.
        guard !(icons + titles + labels).contains(where: { $0 == nil }) else { return }
        let box = Unmanaged.passRetained(ChoiceBox(menu: self, id: id)).toOpaque()
        let count = Int32(items.count)
        icons.withUnsafeMutableBufferPointer { iconBuffer in
            titles.withUnsafeMutableBufferPointer { titleBuffer in
                labels.withUnsafeMutableBufferPointer { labelBuffer in
                    iconBuffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: iconBuffer.count) { iconPointers in
                        titleBuffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: titleBuffer.count) { titlePointers in
                            labelBuffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: labelBuffer.count) { labelPointers in
                                _ = gesto_function_menu_show(
                                    titlePointers, iconPointers, labelPointers, count,
                                    { context, index in
                                        guard let context else { return }
                                        Unmanaged<ChoiceBox>.fromOpaque(context).takeUnretainedValue().chosenIndex = Int(index)
                                    },
                                    nil,
                                    box,
                                    { context in
                                        guard let context else { return }
                                        let choice = Unmanaged<ChoiceBox>.fromOpaque(context).takeRetainedValue()
                                        if let index = choice.chosenIndex {
                                            choice.menu.send(.functionMenuChoose(id: choice.id, index: index))
                                        }
                                    }
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    /// Closes an open menu without a choice. The search menu and the function menu share one popover, so this
    /// closes whichever is open.
    func close() {
        guard isAvailable else { return }
        gesto_search_menu_close()
    }

    /// Carries the menu id and the chosen row from `choose` to `release`.
    private final class ChoiceBox {
        let menu: AgentFunctionMenu
        let id: Int
        var chosenIndex: Int?

        init(menu: AgentFunctionMenu, id: Int) {
            self.menu = menu
            self.id = id
        }
    }
}
#endif

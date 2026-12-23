import Foundation
import GestoCore

/// English texts and number formats of the Wrapped (issue #217). Pure and locale-free, so the tests can check
/// every string; the window, the menu, the notification and the PNG all read from here.
enum WrappedPresentation {
    static let cardHeader = "GESTO WRAPPED"
    static let eyebrow = "YEAR IN REVIEW"
    static let tipsEyebrow = "TRY THESE"
    static let tipsTitle = "Gestures you never used"
    static let tipsEmpty = "You already use every gesture we would suggest."
    static let tryIt = "Try it"
    static let titleCardTitle = "Your gesture style"
    static let back = "Back"
    static let next = "Next"
    static let savePNG = "Save as PNG"
    static let customShortcut = "Custom shortcut"
    static let firstMonth = "first month"
    static let noValue = "—"
    static let notificationTitle = "Your Gesto Wrapped is ready"

    // MARK: - Window, menu, notification, file

    static func menuTitle(year: Int) -> String {
        "Your \(year) Wrapped"
    }

    static func windowTitle(year: Int) -> String {
        "Gesto Wrapped \(year)"
    }

    static func notificationBody(year: Int) -> String {
        "See how you gestured through \(year)."
    }

    static func exportFileName(year: Int) -> String {
        "Gesto-Wrapped-\(year).png"
    }

    // MARK: - Actions

    /// Exhaustive on purpose: a new `GestureAction` must get a title when it is added.
    static func title(for action: GestureAction) -> String {
        switch action {
        case .back: "Back"
        case .forward: "Forward"
        case .undo: "Undo"
        case .redo: "Redo"
        case .closeTab: "Close Tab"
        case .reopenTab: "Reopen Tab"
        case .closeWindow: "Close Window"
        case .hideApp: "Hide App"
        case .openSettings: "Open Settings"
        case .openAppMenu: "App Menu"
        case .quitApp: "Quit App"
        case .newWindow: "New Window"
        case .save: "Save"
        case .saveAs: "Save As"
        case .newFolder: "New Folder"
        case .rename: "Rename"
        case .selectAll: "Select All"
        case .copy: "Copy"
        case .paste: "Paste"
        case .cut: "Cut"
        case .italic: "Italic"
        case .toggleSidebar: "Toggle Sidebar"
        case .openHelp: "Help"
        case .spotlight: "Spotlight"
        case .find: "Find"
        case .switchApp: "Switch App"
        case .screenshot: "Screenshot"
        case .openGestoSettings: "Gesto Settings"
        case .searchMenu: "Search Menu"
        case .appFunctionMenu: "Function Menu"
        }
    }

    static func title(for function: SystemFunction) -> String {
        switch function {
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .toggleMute: "Mute"
        case .brightnessUp: "Brightness Up"
        case .brightnessDown: "Brightness Down"
        case .missionControl: "Mission Control"
        case .playPause: "Play/Pause"
        }
    }

    /// Titles for everything a gesture can count as. A shortcut that was deleted since shows as a custom one.
    static func title(
        for action: UsageAction,
        appName: (String) -> String,
        userShortcutTitle: (String) -> String?
    ) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .system(let function): title(for: function)
        case .userShortcut(let id): userShortcutTitle(id) ?? customShortcut
        case .custom(let title): title
        case .activateApp(let bundleIdentifier): "Switch to \(appName(bundleIdentifier))"
        case .ringLaunch(let bundleIdentifier): "Open \(appName(bundleIdentifier))"
        case .unrecognized: "Unknown action"
        }
    }

    static func tipText(_ tip: WrappedTip) -> String {
        "Try \(tip.gesture.description) for \(title(for: tip.action))."
    }

    // MARK: - Titles

    static func titleName(_ title: WrappedTitle) -> String {
        switch title {
        case .navigator: "The Navigator"
        case .tabTamer: "The Tab Tamer"
        case .closer: "The Closer"
        case .timeTraveler: "The Time Traveler"
        case .launcher: "The Launcher"
        case .shortcutSmith: "The Shortcut Smith"
        case .longReach: "The Long-Reach"
        case .oneStroke: "The One-Stroke"
        case .browserNative: "The Browser Native"
        case .appHopper: "The App Hopper"
        case .loyalist: "The Loyalist"
        case .streakKeeper: "The Streak Keeper"
        case .weekender: "The Weekender"
        case .allRounder: "The All-Rounder"
        }
    }

    static func titleDescription(_ title: WrappedTitle) -> String {
        switch title {
        case .navigator: "Most of your gestures move you through pages and history."
        case .tabTamer: "You live in tabs: open, close and reopen them."
        case .closer: "Closing things is your thing: tabs, windows and apps."
        case .timeTraveler: "Undo and redo are your safety net."
        case .launcher: "You jump to apps, the menu and Spotlight."
        case .shortcutSmith: "Your own shortcuts make up most of your gestures."
        case .longReach: "You draw long, complicated gestures."
        case .oneStroke: "A single straight line is all you need."
        case .browserNative: "Many of your gestures happen in a web browser."
        case .appHopper: "You move between many different apps."
        case .loyalist: "Most of your gestures happen in one app."
        case .streakKeeper: "You gestured on 30 days in a row or more."
        case .weekender: "Weekends are when you gesture the most."
        case .allRounder: "A little bit of everything."
        }
    }

    /// SF Symbol per title. A proposal until the user confirms the set (see plan, open points).
    static func titleSymbol(_ title: WrappedTitle) -> String {
        switch title {
        case .navigator: "arrow.left.arrow.right"
        case .tabTamer: "square.on.square"
        case .closer: "xmark.circle"
        case .timeTraveler: "clock.arrow.circlepath"
        case .launcher: "square.grid.2x2"
        case .shortcutSmith: "command"
        case .longReach: "scribble.variable"
        case .oneStroke: "arrow.right"
        case .browserNative: "globe"
        case .appHopper: "rectangle.3.group"
        case .loyalist: "heart.fill"
        case .streakKeeper: "flame.fill"
        case .weekender: "sun.max.fill"
        case .allRounder: "star.fill"
        }
    }

    // MARK: - Numbers and dates

    /// "12,480": grouped with commas, the same in every locale.
    static func count(_ value: Int) -> String {
        let digits = String(abs(value))
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 {
                result.append(",")
            }
            result.append(character)
        }
        return value < 0 ? "-" + result : result
    }

    /// "Ø 34 per day".
    static func perDay(_ value: Double) -> String {
        "Ø \(count(Int(value.rounded()))) per day"
    }

    /// Spoken form of a gesture for VoiceOver: "left right" instead of "← →".
    static func gestureWords(_ gesture: Gesture) -> String {
        gesture.directions.map { direction in
            switch direction {
            case .up: "up"
            case .down: "down"
            case .left: "left"
            case .right: "right"
            }
        }
        .joined(separator: " ")
    }

    /// "3 h 12 min", "45 min", "59 s", "0 s".
    static func timeSaved(seconds: Int) -> String {
        if seconds >= 3600 {
            return "\(seconds / 3600) h \((seconds % 3600) / 60) min"
        }
        if seconds >= 60 {
            return "\(seconds / 60) min"
        }
        return "\(seconds) s"
    }

    /// "37 %", with a space before the percent sign as in the design.
    static func percent(_ share: Double) -> String {
        "\(Int((share * 100).rounded())) %"
    }

    /// The change against the previous month: "+16 %" or "−5 %" (U+2212 minus), "first month" for January,
    /// "—" when there is no value.
    static func monthChange(_ month: MonthUsage, isFirst: Bool) -> String {
        if isFirst {
            return firstMonth
        }
        guard let change = month.changeFromPrevious else {
            return noValue
        }
        let rounded = Int((abs(change) * 100).rounded())
        return change < 0 ? "\u{2212}\(rounded) %" : "+\(rounded) %"
    }

    /// "14 March": day first, then the English month name.
    static func dayText(_ day: UsageDay) -> String {
        "\(day.day) \(monthName(day.month))"
    }

    private static let monthNames = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]

    static func monthName(_ month: Int) -> String {
        monthNames[month - 1]
    }

    /// "03 / 09" for the third of the nine cards.
    static func pageIndicator(_ card: WrappedCard) -> String {
        let total = WrappedCard.allCases.count
        return "\(twoDigits(card.rawValue + 1)) / \(twoDigits(total))"
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}

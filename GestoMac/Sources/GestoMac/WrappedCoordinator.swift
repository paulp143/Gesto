import AppKit
import GestoCore
import Observation
import os

/// What the status menu shows: the Wrapped year to offer, or `nil` for no menu entry (issue #217).
@MainActor
@Observable
final class WrappedMenuModel {
    var availableYear: Int?
}

/// Decides what the Wrapped shows and when (issues #217, #219): the menu entry, the one-time permission request,
/// the notification, and opening the window. Everything runs on events (launch, day change, wake); there is no
/// timer and no polling. Refreshes never overlap: a refresh requested meanwhile runs once more afterwards.
@MainActor
final class WrappedCoordinator {
    static let stateKey = "wrappedNotificationState"
    static let failureText = "Your Wrapped could not be created."
    static let noDataText = "No gestures were counted for this year."
    private static let log = Logger(subsystem: "com.gesto.app", category: "Wrapped")

    /// The menu entry this coordinator keeps up to date. The app owns it, so the menu can observe it from launch.
    let menu: WrappedMenuModel

    private let recorder: UsageRecorder
    private let notifications: any WrappedNotificationCenter
    private let window: WrappedWindowController
    private let stateDefaults: UserDefaults
    private let calendar: Calendar
    private let now: @MainActor () -> Date
    private let bindings: @MainActor () -> (ActionBindings, Set<GestureAction>)
    private let userShortcuts: @MainActor () -> [UserShortcut]
    private let appName: @MainActor (String) -> String?
    private let exporter: any WrappedExporting
    private let showError: @MainActor (String) -> Void
    private let dayChanges: NotificationCenter
    private let wakes: NotificationCenter
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var isRefreshing = false
    private var needsAnotherRefresh = false

    init(
        recorder: UsageRecorder,
        menu: WrappedMenuModel = WrappedMenuModel(),
        notifications: any WrappedNotificationCenter,
        window: WrappedWindowController,
        stateDefaults: UserDefaults = .standard,
        calendar: Calendar = UsageTrackingController.defaultCalendar(),
        now: @escaping @MainActor () -> Date = { Date() },
        bindings: @escaping @MainActor () -> (ActionBindings, Set<GestureAction>),
        userShortcuts: @escaping @MainActor () -> [UserShortcut],
        appName: @escaping @MainActor (String) -> String?,
        exporter: any WrappedExporting,
        showError: @escaping @MainActor (String) -> Void,
        dayChanges: NotificationCenter = .default,
        wakes: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        self.recorder = recorder
        self.menu = menu
        self.notifications = notifications
        self.window = window
        self.stateDefaults = stateDefaults
        self.calendar = calendar
        self.now = now
        self.bindings = bindings
        self.userShortcuts = userShortcuts
        self.appName = appName
        self.exporter = exporter
        self.showError = showError
        self.dayChanges = dayChanges
        self.wakes = wakes
    }

    /// Observes the day change and the wake-up, then refreshes once. No timer.
    func start() {
        guard observers.isEmpty else { return }
        let trigger: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in
                await self?.refresh()
            }
        }
        observers = [
            (dayChanges, dayChanges.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: nil, using: trigger)),
            (wakes, wakes.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil, using: trigger)),
        ]
        Task { @MainActor in
            await refresh()
        }
    }

    func invalidate() {
        for observer in observers {
            observer.center.removeObserver(observer.token)
        }
        observers = []
    }

    /// Recomputes the menu entry and runs one step of the notification policy. A refresh that is requested while
    /// one runs sets a flag and runs once more when the first is done.
    func refresh() async {
        if isRefreshing {
            needsAnotherRefresh = true
            return
        }
        isRefreshing = true
        repeat {
            needsAnotherRefresh = false
            await refreshOnce()
        } while needsAnotherRefresh
        isRefreshing = false
    }

    /// After the statistics were deleted: the menu entry disappears because the year has no data any more.
    func statisticsDeleted() async {
        await refresh()
    }

    /// Opens the Wrapped of a finished year (menu entry or notification click).
    func openWrapped(year: Int) async {
        guard let period = WrappedPeriod(year: year) else {
            showError(Self.failureText)
            return
        }
        await present(period: period)
    }

    /// Opens a notification click by its identifier, `wrapped-<year>` (plus the debug test identifier).
    func notificationOpened(identifier: String) async {
        #if DEBUG
        if identifier == Self.testNotificationIdentifier {
            openSamplePreview()
            return
        }
        #endif
        let prefix = "wrapped-"
        guard identifier.hasPrefix(prefix), let year = Int(identifier.dropFirst(prefix.count)) else { return }
        await openWrapped(year: year)
    }

    // MARK: - Refresh

    private func refreshOnce() async {
        let today = UsageDay(date: now(), calendar: calendar)
        let available = WrappedPeriod.availableYear(on: today)
        let notifyYear = WrappedPeriod.notificationYear(on: today)
        let years: Set<Int> = [available, notifyYear]
        let withData: Set<Int>
        do {
            withData = try await recorder.read { store in
                try years.filter { try Self.hasGestures(store: store, year: $0) }
            }
        } catch {
            Self.log.error("Reading the usage for Wrapped failed: \(String(describing: type(of: error)), privacy: .public)")
            menu.availableYear = nil
            return
        }
        menu.availableYear = withData.contains(available) ? available : nil

        let step = WrappedNotificationPolicy.step(
            today: today,
            state: loadState(),
            hasData: withData.contains(notifyYear),
            authorization: await notifications.authorization()
        )
        switch step {
        case .none:
            return
        case .requestPermission(let year):
            let granted = await notifications.requestAuthorization()
            var state = loadState()
            state.permissionRequestedYear = year
            saveState(state)
            // A permission granted now may be the one the notification needs today: run the policy once more.
            if granted {
                needsAnotherRefresh = true
            }
        case .notify(let year):
            do {
                try await notifications.post(
                    identifier: "wrapped-\(year)",
                    title: WrappedPresentation.notificationTitle,
                    body: WrappedPresentation.notificationBody(year: year)
                )
                // Marked only after the system accepted the notification, so a failure is retried later.
                var state = loadState()
                state.notifiedYear = year
                saveState(state)
            } catch {
                Self.log.error("Posting the Wrapped notification failed")
            }
        }
    }

    /// `true` if the year has at least one counted gesture in its Wrapped period. Runs on the store, off the main actor.
    nonisolated private static func hasGestures(store: any UsageStore, year: Int) throws -> Bool {
        guard let period = WrappedPeriod(year: year) else { return false }
        return try store.load(year: year).hasGestures(in: period)
    }

    // MARK: - Opening

    private func present(period: WrappedPeriod) async {
        do {
            let (usage, earliest) = try await recorder.read { store in
                (try store.load(year: period.firstDay.year), try store.earliestDay())
            }
            let (actionBindings, disabled) = bindings()
            guard let report = WrappedReportBuilder.build(
                usage: usage,
                period: period,
                trackingStart: earliest,
                bindings: actionBindings,
                disabledActions: disabled,
                browserBundleIdentifiers: SupportedBrowser.bundleIdentifiers
            ) else {
                showError(Self.noDataText)
                return
            }
            let titles = Dictionary(
                userShortcuts().map { ($0.id, $0.title) },
                uniquingKeysWith: { _, last in last }
            )
            window.show(model: WrappedModel(
                report: report,
                appName: appName,
                userShortcutTitles: titles,
                exporter: exporter
            ))
        } catch {
            Self.log.error("Reading the usage for Wrapped failed: \(String(describing: type(of: error)), privacy: .public)")
            showError(Self.failureText)
        }
    }

    // MARK: - State

    private func loadState() -> WrappedNotificationState {
        guard let data = stateDefaults.data(forKey: Self.stateKey) else { return WrappedNotificationState() }
        return (try? JSONDecoder().decode(WrappedNotificationState.self, from: data)) ?? WrappedNotificationState()
    }

    private func saveState(_ state: WrappedNotificationState) {
        if let data = try? JSONEncoder().encode(state) {
            stateDefaults.set(data, forKey: Self.stateKey)
        }
    }

    #if DEBUG
    static let testNotificationIdentifier = "wrapped-test"
    static let testDeniedText = "Notifications for Gesto are turned off. Turn them on in System Settings."

    /// The Debug preview with the sample report. Shown by the "Wrapped Preview (Sample)" menu item.
    func openSamplePreview() {
        window.show(model: WrappedModel(
            report: WrappedSampleData.report(),
            appName: appName,
            userShortcutTitles: ["sample": "Reload Window"],
            exporter: exporter
        ))
    }

    /// The Debug preview of the current year up to today, from the real data.
    func openPreviewOfCurrentYear() async {
        let today = UsageDay(date: now(), calendar: calendar)
        guard let period = WrappedPeriod(year: today.year, lastDay: today) else {
            showError(Self.failureText)
            return
        }
        await present(period: period)
    }

    /// Posts a test notification right away. It does not change the stored state, so the real one still comes on
    /// 1 December.
    func sendTestNotification() async {
        switch await notifications.authorization() {
        case .notDetermined:
            guard await notifications.requestAuthorization() else {
                showError(Self.testDeniedText)
                return
            }
        case .denied:
            showError(Self.testDeniedText)
            return
        case .authorized:
            break
        }
        do {
            try await notifications.post(
                identifier: Self.testNotificationIdentifier,
                title: WrappedPresentation.notificationTitle,
                body: WrappedPresentation.notificationBody(year: 2027)
            )
        } catch {
            showError("The test notification could not be posted.")
        }
    }
    #endif
}

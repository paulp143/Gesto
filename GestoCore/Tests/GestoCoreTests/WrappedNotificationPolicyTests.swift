import Foundation
import Testing
import GestoCore

@Suite("WrappedNotificationPolicy")
struct WrappedNotificationPolicyTests {
    private static func day(_ year: Int, _ month: Int, _ day: Int) -> UsageDay {
        UsageDay(year: year, month: month, day: day)!
    }

    @Test("31 October is never a notification day, the Wrapped of the previous year has no data here")
    func octoberGivesNothing() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 10, 31), state: WrappedNotificationState(), hasData: false, authorization: .notDetermined
        )
        #expect(step == .none)
    }

    @Test("1 November with data asks for permission once")
    func askedOnFirstNovember() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 11, 1), state: WrappedNotificationState(), hasData: true, authorization: .notDetermined
        )
        #expect(step == .requestPermission(year: 2027))
    }

    @Test("after the request on 1 November, 2 November does not ask again")
    func notAskedTwice() {
        let state = WrappedNotificationState(permissionRequestedYear: 2027)
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 11, 2), state: state, hasData: true, authorization: .notDetermined
        )
        #expect(step == .none)
    }

    @Test("the permission is never asked outside November and December of the year it is for")
    func noPermissionRequestInMarch() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 3, 10), state: WrappedNotificationState(), hasData: true, authorization: .notDetermined
        )
        #expect(step == .none)
    }

    @Test("during November nothing is posted, even when authorized")
    func noNotificationInNovember() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 11, 15), state: WrappedNotificationState(permissionRequestedYear: 2027),
            hasData: true, authorization: .authorized
        )
        #expect(step == .none)
    }

    @Test("1 December with permission posts the notification for the year")
    func postedOnFirstDecember() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 12, 1), state: WrappedNotificationState(permissionRequestedYear: 2027),
            hasData: true, authorization: .authorized
        )
        #expect(step == .notify(year: 2027))
    }

    @Test("a year that was already notified is not posted again")
    func notifiedOnce() {
        let state = WrappedNotificationState(notifiedYear: 2027, permissionRequestedYear: 2027)
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 12, 20), state: state, hasData: true, authorization: .authorized
        )
        #expect(step == .none)
    }

    @Test("denied permission gives nothing and no new request")
    func deniedGivesNothing() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 12, 1), state: WrappedNotificationState(permissionRequestedYear: 2027),
            hasData: true, authorization: .denied
        )
        #expect(step == .none)
    }

    @Test("without data for the year nothing happens")
    func noDataGivesNothing() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2027, 12, 1), state: WrappedNotificationState(), hasData: false, authorization: .authorized
        )
        #expect(step == .none)
    }

    @Test("in January the year before is still the one notified, if it was not posted yet")
    func januaryStillNotifiesPreviousYear() {
        let step = WrappedNotificationPolicy.step(
            today: Self.day(2028, 1, 5), state: WrappedNotificationState(permissionRequestedYear: 2027),
            hasData: true, authorization: .authorized
        )
        #expect(step == .notify(year: 2027))
    }

    @Test("a notification is posted only from 1 December to 31 January, never later in the year")
    func noCatchUpAfterJanuary() {
        let authorized = WrappedNotificationState(permissionRequestedYear: 2027)
        let june = WrappedNotificationPolicy.step(
            today: Self.day(2028, 6, 1), state: authorized, hasData: true, authorization: .authorized
        )
        let february = WrappedNotificationPolicy.step(
            today: Self.day(2028, 2, 1), state: authorized, hasData: true, authorization: .authorized
        )
        let lastJanuaryDay = WrappedNotificationPolicy.step(
            today: Self.day(2028, 1, 31), state: authorized, hasData: true, authorization: .authorized
        )
        #expect(june == .none)
        #expect(february == .none)
        #expect(lastJanuaryDay == .notify(year: 2027))
    }

    @Test("the state survives a round trip through JSON")
    func stateRoundTrip() throws {
        let state = WrappedNotificationState(notifiedYear: 2027, permissionRequestedYear: 2027)
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(WrappedNotificationState.self, from: data)
        #expect(decoded == state)
    }
}

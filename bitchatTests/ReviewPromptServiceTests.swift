//
// ReviewPromptServiceTests.swift
// bitchatTests
//
// Tests for when the app asks for an App Store rating.
//

import Foundation
import Testing
@testable import bitchat

private final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }

    func advance(days: Double = 0, hours: Double = 0) {
        now = now.addingTimeInterval(days * 86_400 + hours * 3_600)
    }
}

private let reviewTestCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar
}()

/// 2027-01-15 08:00 UTC: far enough from midnight that +1h stays on the same
/// calendar day and +1 day is always a new one.
private let reviewTestStart = Date(timeIntervalSince1970: 1_800_000_000)

private func makeDefaults() -> UserDefaults {
    let suite = "ReviewPromptServiceTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite) ?? .standard
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

@MainActor
private func makeService(
    defaults: UserDefaults,
    clock: TestClock,
    version: String = "1.0.1",
    center: NotificationCenter = NotificationCenter()
) -> ReviewPromptService {
    ReviewPromptService(
        defaults: defaults,
        notificationCenter: center,
        calendar: reviewTestCalendar,
        appVersion: version,
        now: { clock.now }
    )
}

@Suite("ReviewPromptService")
struct ReviewPromptServiceTests {

    @Test("Nothing happens before a milestone")
    @MainActor
    func freshInstallIsNotDue() {
        let service = makeService(defaults: makeDefaults(), clock: TestClock(reviewTestStart))
        #expect(service.isPromptDue == false)
    }

    @Test("First acknowledged offline delivery makes a prompt due")
    @MainActor
    func firstOfflineDeliveryIsDue() {
        let service = makeService(defaults: makeDefaults(), clock: TestClock(reviewTestStart))
        service.record(.offlineMessageDelivered)
        #expect(service.isPromptDue)
    }

    @Test("Discovery alone needs a second day before it is due")
    @MainActor
    func discoveryNeedsASecondDay() {
        let clock = TestClock(reviewTestStart)
        let service = makeService(defaults: makeDefaults(), clock: clock)

        service.record(.peerDiscovered)
        #expect(service.isPromptDue == false)

        clock.advance(hours: 1)
        service.record(.peerDiscovered)
        #expect(service.isPromptDue == false, "same calendar day must not count twice")

        clock.advance(days: 1)
        service.record(.peerDiscovered)
        #expect(service.isPromptDue)
    }

    @Test("Asked once per app version")
    @MainActor
    func askedOncePerVersion() {
        let service = makeService(defaults: makeDefaults(), clock: TestClock(reviewTestStart))
        service.record(.offlineMessageDelivered)
        #expect(service.isPromptDue)

        service.promptWasPresented()
        #expect(service.isPromptDue == false)

        service.record(.offlineMessageDelivered)
        #expect(service.isPromptDue == false)
    }

    @Test("A new version still waits out the spacing window")
    @MainActor
    func newVersionWaitsForSpacing() {
        let defaults = makeDefaults()
        let clock = TestClock(reviewTestStart)
        let first = makeService(defaults: defaults, clock: clock, version: "1.0.1")
        first.record(.offlineMessageDelivered)
        first.promptWasPresented()

        clock.advance(days: 30)
        let second = makeService(defaults: defaults, clock: clock, version: "1.0.2")
        second.record(.offlineMessageDelivered)
        #expect(second.isPromptDue == false)

        clock.advance(days: Double(ReviewPromptPolicy.minDaysBetweenPrompts))
        second.record(.offlineMessageDelivered)
        #expect(second.isPromptDue)
    }

    @Test("Progress survives a relaunch")
    @MainActor
    func stateSurvivesRelaunch() {
        let defaults = makeDefaults()
        let clock = TestClock(reviewTestStart)
        makeService(defaults: defaults, clock: clock).record(.offlineMessageDelivered)

        let relaunched = makeService(defaults: defaults, clock: clock)
        #expect(relaunched.isPromptDue == false, "due is recomputed on the next milestone, not on launch")
        relaunched.record(.peerDiscovered)
        #expect(relaunched.isPromptDue)
    }

    @Test("Panic wipe forgets activity but not the fact that we already asked")
    @MainActor
    func resetActivityKeepsAskedHistory() {
        let clock = TestClock(reviewTestStart)
        let service = makeService(defaults: makeDefaults(), clock: clock)
        service.record(.offlineMessageDelivered)
        service.resetActivity()
        #expect(service.isPromptDue == false)

        service.record(.peerDiscovered)
        #expect(service.isPromptDue == false, "one discovery after a wipe is not enough")

        service.record(.offlineMessageDelivered)
        #expect(service.isPromptDue)
        service.promptWasPresented()
        service.resetActivity()
        service.record(.offlineMessageDelivered)
        #expect(service.isPromptDue == false, "asked-already bookkeeping survives the wipe")
    }

    @Test("Milestones posted as notifications reach the service")
    @MainActor
    func notificationRouteRecordsMilestone() async {
        let center = NotificationCenter()
        let service = makeService(
            defaults: makeDefaults(),
            clock: TestClock(reviewTestStart),
            center: center
        )

        ReviewMilestone.offlineMessageDelivered.post(center: center)

        let deadline = Date().addingTimeInterval(2)
        while !service.isPromptDue, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(service.isPromptDue)
    }
}

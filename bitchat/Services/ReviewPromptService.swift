//
// ReviewPromptService.swift
// bitchat
//
// This is free and unencumbered software released into the public domain.
// For more information, see <https://unlicense.org>
//

import Combine
import Foundation

extension Notification.Name {
    /// Posted on the main actor when the app reaches a moment that proves it
    /// worked. Observed by `ReviewPromptService`; the coordinators that post it
    /// know nothing about ratings.
    static let reviewMilestoneReached = Notification.Name("bitchat.reviewMilestoneReached")
}

/// "It worked" moments that justify asking for an App Store rating.
enum ReviewMilestone: String {
    /// A nearby peer finished announce verification and connected.
    case peerDiscovered
    /// A private message sent without internet was acknowledged by its recipient.
    case offlineMessageDelivered

    static let userInfoKey = "milestone"

    @MainActor
    func post(center: NotificationCenter = .default) {
        center.post(name: .reviewMilestoneReached, object: nil, userInfo: [Self.userInfoKey: rawValue])
    }
}

/// Counters and dates only. No peer IDs, message IDs or per-event timestamps
/// are stored, so there is nothing here that identifies who the user talked to.
struct ReviewPromptState: Codable, Equatable {
    var offlineDeliveries = 0
    /// Distinct calendar days on which a peer was discovered.
    var discoveryDays = 0
    var lastDiscoveryDay: Date?
    var lastPromptDate: Date?
    var lastPromptedVersion: String?
}

enum ReviewPromptPolicy {
    /// Apple shows the system sheet at most three times per 365 days. Spacing
    /// our own requests 120 days apart keeps us inside that budget.
    static let minDaysBetweenPrompts = 120

    /// A discovery alone is not a conversation. Require the user to come back
    /// and find someone on a second day before asking. Set to 1 to ask on the
    /// first discovery.
    static let requiredDiscoveryDays = 2

    /// Lets the success UI (delivery check, "peer connected" line) land before
    /// the system sheet covers it.
    static let settleNanoseconds: UInt64 = 2_500_000_000

    static func isEligible(
        _ state: ReviewPromptState,
        now: Date,
        appVersion: String,
        calendar: Calendar = .current
    ) -> Bool {
        guard state.lastPromptedVersion != appVersion else { return false }
        if let last = state.lastPromptDate {
            let days = calendar.dateComponents([.day], from: last, to: now).day ?? 0
            guard days >= minDaysBetweenPrompts else { return false }
        }
        return state.offlineDeliveries >= 1 || state.discoveryDays >= requiredDiscoveryDays
    }
}

/// Decides *when* to ask for a rating. `ReviewPromptHost` decides *whether the
/// UI can show it right now* and performs the system call.
///
/// Milestones arrive as notifications so the delivery and transport
/// coordinators keep their narrow contexts and stay free of rating logic.
@MainActor
final class ReviewPromptService: ObservableObject {
    static let shared = ReviewPromptService()

    /// True while a prompt is owed. Cleared by `promptWasPresented()`.
    @Published private(set) var isPromptDue = false

    private static let storageKey = "bitchat.reviewPrompt.state.v1"

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let appVersion: String
    private let now: () -> Date
    private var state: ReviewPromptState
    private var observer: AnyCancellable?

    init(
        defaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default,
        calendar: Calendar = .current,
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.appVersion = appVersion
        self.now = now
        self.state = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(ReviewPromptState.self, from: $0) }
            ?? ReviewPromptState()
        self.observer = notificationCenter
            .publisher(for: .reviewMilestoneReached)
            .receive(on: DispatchQueue.main)
            .compactMap { note in
                (note.userInfo?[ReviewMilestone.userInfoKey] as? String)
                    .flatMap(ReviewMilestone.init(rawValue:))
            }
            .sink { [weak self] milestone in
                self?.record(milestone)
            }
    }

    func record(_ milestone: ReviewMilestone) {
        let today = now()
        switch milestone {
        case .offlineMessageDelivered:
            state.offlineDeliveries += 1
        case .peerDiscovered:
            let isNewDay = state.lastDiscoveryDay.map { !calendar.isDate($0, inSameDayAs: today) } ?? true
            if isNewDay {
                state.discoveryDays += 1
                state.lastDiscoveryDay = today
            }
        }
        persist()
        updateDueFlag(at: today)
    }

    /// Call right after asking the system for the sheet. The system may decline
    /// to show it (its own throttle); we count the ask either way so we never
    /// retry within the same version.
    func promptWasPresented() {
        state.lastPromptDate = now()
        state.lastPromptedVersion = appVersion
        persist()
        isPromptDue = false
    }

    /// Panic wipe: forget what the user did, keep the "already asked"
    /// bookkeeping so a wipe cannot be used to re-trigger the sheet.
    func resetActivity() {
        state.offlineDeliveries = 0
        state.discoveryDays = 0
        state.lastDiscoveryDay = nil
        persist()
        isPromptDue = false
    }

    private func updateDueFlag(at date: Date) {
        let due = ReviewPromptPolicy.isEligible(state, now: date, appVersion: appVersion, calendar: calendar)
        if isPromptDue != due {
            isPromptDue = due
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

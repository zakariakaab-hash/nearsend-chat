//
// ReviewPromptHost.swift
// bitchat
//
// This is free and unencumbered software released into the public domain.
// For more information, see <https://unlicense.org>
//

import StoreKit
import SwiftUI

/// Presents the system rating sheet when `ReviewPromptService` says one is
/// due, but only after the app has been in the foreground for the settle delay.
///
/// Leaving the foreground cancels the pending ask (so a prompt never lands on
/// top of the app switcher or a lock screen); coming back re-schedules it.
private struct ReviewPromptHost: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var service: ReviewPromptService
    @State private var pending: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .onReceive(service.$isPromptDue) { isDue in
                schedule(isDue: isDue)
            }
            .onChange(of: scenePhase) { _ in
                schedule(isDue: service.isPromptDue)
            }
    }

    private func schedule(isDue: Bool) {
        pending?.cancel()
        pending = nil
        guard isDue, scenePhase == .active else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: ReviewPromptPolicy.settleNanoseconds)
            // Cancelled by a scene change or a newer schedule: do nothing.
            guard !Task.isCancelled, service.isPromptDue else { return }
            requestReview()
            service.promptWasPresented()
        }
    }
}

extension View {
    /// Attach once at the root of the window.
    @MainActor
    func reviewPromptHost(_ service: ReviewPromptService = .shared) -> some View {
        modifier(ReviewPromptHost(service: service))
    }
}

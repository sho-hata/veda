import Foundation
import Testing

@testable import Veda

@MainActor
struct TransAmSettingsTests {
    @Test func startsInStandby() {
        let settings = TransAmSettings()
        #expect(settings.phase == .standby)
        #expect(!settings.isEnabled)
        #expect(!settings.isActivating)
        #expect(!settings.isDeactivating)
        #expect(settings.selectedNotchControl == nil)
    }

    @Test func activationGoesThroughSequenceBeforeBecomingActive() {
        let settings = TransAmSettings()

        settings.activateTransAm()
        #expect(settings.isActivating)
        #expect(!settings.isEnabled)
        #expect(settings.selectedNotchControl == nil)

        settings.finishActivationSequence()
        #expect(settings.phase == .active)
        #expect(settings.isEnabled)
        #expect(!settings.isActivating)
        #expect(settings.selectedNotchControl == .pause)
    }

    @Test func deactivationGoesThroughReverseSequenceBeforeBecomingStandby() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)
        #expect(settings.selectedNotchControl == .pause)

        let deactivateAt = t0.addingTimeInterval(60)
        settings.deactivateTransAm(now: deactivateAt)
        #expect(settings.isDeactivating)
        #expect(!settings.isEnabled)
        #expect(settings.selectedNotchControl == nil)
        #expect(settings.phase == .deactivating(startedAt: deactivateAt, fromRemaining: 24 * 60))

        // 解除シークエンス中の再起動・再解除は無視される
        settings.activateTransAm(now: deactivateAt.addingTimeInterval(0.1))
        #expect(settings.phase == .deactivating(startedAt: deactivateAt, fromRemaining: 24 * 60))

        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
        #expect(!settings.isDeactivating)
        #expect(settings.selectedNotchControl == nil)
    }

    @Test func activateIsIgnoredUnlessStandby() {
        let settings = TransAmSettings()
        settings.activateTransAm()
        let firstPhase = settings.phase

        settings.activateTransAm()
        #expect(settings.phase == firstPhase)

        settings.finishActivationSequence()
        settings.activateTransAm()
        #expect(settings.phase == .active)
    }

    @Test func finishingWithoutActivationKeepsStandby() {
        let settings = TransAmSettings()
        settings.finishActivationSequence()
        #expect(settings.phase == .standby)
        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
    }

    @Test func isEnabledSetterDrivesPhase() {
        let settings = TransAmSettings()

        settings.isEnabled = true
        #expect(settings.isActivating)

        settings.finishActivationSequence()
        settings.isEnabled = false
        #expect(settings.isDeactivating)
        #expect(!settings.isEnabled)

        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
    }

    @Test func phaseChangeNotifiesVisualAndTrackingObservers() {
        let settings = TransAmSettings()
        var visualCount = 0
        var trackingCount = 0
        settings.onVisualChange = { visualCount += 1 }
        settings.onTrackingStateChange = { trackingCount += 1 }

        settings.activateTransAm()
        settings.finishActivationSequence()
        settings.deactivateTransAm()
        settings.finishDeactivationSequence()

        #expect(visualCount == 4)
        #expect(trackingCount == 4)
    }

    @Test func visualOnlySettingsDoNotRestartTracking() {
        let settings = TransAmSettings()
        var trackingCount = 0
        settings.onTrackingStateChange = { trackingCount += 1 }

        settings.fadeDuration = 0.8
        settings.glowIntensity = 1.2
        settings.spawnIntervalMs = 40

        #expect(trackingCount == 0)
    }

    @Test(arguments: [(16.0, 0.016), (26.0, 0.026), (100.0, 0.1)])
    func spawnIntervalIsConvertedToSeconds(milliseconds: Double, seconds: Double) {
        let settings = TransAmSettings()
        settings.spawnIntervalMs = milliseconds
        settings.externalSpawnIntervalMs = milliseconds
        #expect(abs(settings.spawnIntervalSeconds - seconds) < 1e-9)
        #expect(abs(settings.externalSpawnIntervalSeconds - seconds) < 1e-9)
    }

    @Test func pomodoroLifecycleTransitionsFromFocusToRestToIdle() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(settings.pomodoroState == .idle)
        #expect(settings.pomodoroFocusDuration == 25 * 60)
        #expect(settings.pomodoroBreakDuration == 5 * 60)

        settings.activateTransAm(now: t0)
        #expect(settings.pomodoroState == .idle)

        let focusStart = t0.addingTimeInterval(0.9)
        settings.finishActivationSequence(now: focusStart)
        let focusEnd = focusStart.addingTimeInterval(25 * 60)
        #expect(settings.phase == .active)
        #expect(settings.pomodoroState == .focus(startedAt: focusStart, endsAt: focusEnd))
        let remainingAfter1Min = settings.pomodoroState.remainingTime(at: focusStart.addingTimeInterval(60))
        #expect(abs((remainingAfter1Min ?? -1) - 24 * 60) < 1e-6)

        // 25 分経過前はまだトランザム継続
        settings.advancePomodoroIfNeeded(now: focusEnd.addingTimeInterval(-0.01))
        #expect(settings.phase == .active)
        #expect(settings.pomodoroState.isFocus)

        // 25 分経過で解除シークエンスを経由して 5 分間のノーマルモード休憩へ
        settings.advancePomodoroIfNeeded(now: focusEnd)
        let restEnd = focusEnd.addingTimeInterval(5 * 60)
        #expect(settings.phase == .deactivating(startedAt: focusEnd, fromRemaining: 0.0))
        #expect(!settings.isEnabled)
        #expect(settings.pomodoroState == .rest(startedAt: focusEnd, endsAt: restEnd))

        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)

        // 5 分経過前は休憩継続
        settings.advancePomodoroIfNeeded(now: restEnd.addingTimeInterval(-0.01))
        #expect(settings.phase == .standby)
        #expect(settings.pomodoroState.isRest)

        // 5 分経過後はスタンバイ待機（自動再起動しない）
        settings.advancePomodoroIfNeeded(now: restEnd)
        #expect(settings.phase == .standby)
        #expect(!settings.isEnabled)
        #expect(settings.pomodoroState == .idle)
    }

    @Test func pomodoroEventsFireOnlyWhenTimersExpire() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // 通常の流れ: 集中満了 → 休憩満了
        let settings = TransAmSettings()
        var events: [TransAmSettings.PomodoroEvent] = []
        settings.onPomodoroEvent = { events.append($0) }
        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)
        settings.advancePomodoroIfNeeded(now: t0.addingTimeInterval(25 * 60 - 1))
        #expect(events.isEmpty)
        settings.advancePomodoroIfNeeded(now: t0.addingTimeInterval(25 * 60))
        #expect(events == [.focusEnded])
        settings.finishDeactivationSequence()
        settings.advancePomodoroIfNeeded(now: t0.addingTimeInterval(30 * 60))
        #expect(events == [.focusEnded, .restEnded])
        settings.advancePomodoroIfNeeded(now: t0.addingTimeInterval(31 * 60))
        #expect(events == [.focusEnded, .restEnded])

        // スリープ明けで休憩まで満了済み: 休憩終了だけを通知
        let overdue = TransAmSettings()
        var overdueEvents: [TransAmSettings.PomodoroEvent] = []
        overdue.onPomodoroEvent = { overdueEvents.append($0) }
        overdue.activateTransAm(now: t0)
        overdue.finishActivationSequence(now: t0)
        overdue.advancePomodoroIfNeeded(now: t0.addingTimeInterval(35 * 60))
        #expect(overdueEvents == [.restEnded])

        // 手動のスタンバイ復帰では通知しない
        let manual = TransAmSettings()
        var manualEvents: [TransAmSettings.PomodoroEvent] = []
        manual.onPomodoroEvent = { manualEvents.append($0) }
        manual.activateTransAm(now: t0)
        manual.finishActivationSequence(now: t0)
        manual.deactivateTransAm(now: t0.addingTimeInterval(10))
        manual.finishDeactivationSequence()
        manual.advancePomodoroIfNeeded(now: t0.addingTimeInterval(35 * 60))
        #expect(manualEvents.isEmpty)
    }

    @Test func activatingDuringRestSkipsBreakAndStartsTransAm() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)
        settings.advancePomodoroIfNeeded(now: t0.addingTimeInterval(25 * 60))
        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
        #expect(settings.pomodoroState.isRest)

        let reactivateAt = t0.addingTimeInterval(26 * 60)
        settings.activateTransAm(now: reactivateAt)
        #expect(settings.phase == .activating(startedAt: reactivateAt))
        #expect(settings.pomodoroState == .idle)
    }

    @Test func manualDeactivationCancelsPomodoroWithoutEnteringRest() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)
        #expect(settings.pomodoroState.isFocus)

        let stopAt = t0.addingTimeInterval(10)
        settings.deactivateTransAm(now: stopAt)
        #expect(settings.isDeactivating)
        #expect(!settings.isEnabled)
        #expect(settings.pomodoroState == .idle)

        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
        #expect(settings.pomodoroState == .idle)
    }

    @Test func overdueAdvanceAfterSleepHandlesPartialAndCompletedRest() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // 27 分後（休憩 2 分経過・残り 3 分）
        let partialSettings = TransAmSettings()
        partialSettings.activateTransAm(now: t0)
        partialSettings.finishActivationSequence(now: t0)
        let after27Min = t0.addingTimeInterval(27 * 60)
        partialSettings.advancePomodoroIfNeeded(now: after27Min)
        #expect(partialSettings.phase == .deactivating(startedAt: after27Min, fromRemaining: 0.0))
        #expect(partialSettings.pomodoroState.isRest)
        let remainingRest = partialSettings.pomodoroState.remainingTime(at: after27Min)
        #expect(abs((remainingRest ?? -1) - 3 * 60) < 1e-6)

        // 解除シークエンス所要時間経過後に advancePomodoroIfNeeded を呼ぶとスタンバイへ確定
        partialSettings.advancePomodoroIfNeeded(
            now: after27Min.addingTimeInterval(TransAmSettings.deactivationSequenceDuration)
        )
        #expect(partialSettings.phase == .standby)

        // 35 分後（集中も休憩も完了済み）
        let completedSettings = TransAmSettings()
        completedSettings.activateTransAm(now: t0)
        completedSettings.finishActivationSequence(now: t0)
        let after35Min = t0.addingTimeInterval(35 * 60)
        completedSettings.advancePomodoroIfNeeded(now: after35Min)
        #expect(completedSettings.phase == .deactivating(startedAt: after35Min, fromRemaining: 0.0))
        #expect(completedSettings.pomodoroState == .idle)
        completedSettings.finishDeactivationSequence()
        #expect(completedSettings.phase == .standby)
    }

    @Test func scheduledTimerAutomaticallyAdvancesFocusAndRest() async throws {
        let settings = TransAmSettings()
        settings.pomodoroFocusDuration = 0.05
        settings.pomodoroBreakDuration = 1.20

        settings.activateTransAm()
        settings.finishActivationSequence()
        #expect(settings.phase == .active)
        #expect(settings.pomodoroState.isFocus)

        // 集中終了を待機して自動で解除シークエンス＆ノーマル休憩へ切り替わることを確認
        var enteredRest = false
        let restDeadline = Date().addingTimeInterval(5.0)
        while Date() < restDeadline {
            if settings.pomodoroState.isRest {
                enteredRest = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(enteredRest)
        #expect(settings.isDeactivating)
        #expect(!settings.isEnabled)
        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)

        // 休憩終了を待機して自動で待機状態へ戻ることを確認
        var returnedToIdle = false
        let idleDeadline = Date().addingTimeInterval(5.0)
        while Date() < idleDeadline {
            if settings.pomodoroState == .idle {
                returnedToIdle = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(returnedToIdle)
        #expect(settings.phase == .standby)
    }

    @Test func pauseAndResumePreservesRemainingTimeAndTogglesAfterimageEffect() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        var visualCount = 0
        var trackingCount = 0
        settings.onVisualChange = { visualCount += 1 }
        settings.onTrackingStateChange = { trackingCount += 1 }

        // スタンバイ中の一時停止・再開は無視される
        settings.pauseTransAm(now: t0)
        settings.resumeTransAm(now: t0)
        #expect(!settings.isPaused)
        #expect(visualCount == 0)
        #expect(trackingCount == 0)

        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)
        #expect(settings.phase == .active)
        #expect(settings.isEnabled)
        #expect(!settings.isPaused)

        // 10 分経過時点で一時停止（残り 15 分）
        let pauseAt = t0.addingTimeInterval(10 * 60)
        settings.pauseTransAm(now: pauseAt)
        #expect(settings.phase == .active)
        #expect(settings.isPaused)
        #expect(!settings.isEnabled)
        #expect(settings.pomodoroState == .pausedFocus(remaining: 15 * 60))
        #expect(visualCount == 3)
        #expect(trackingCount == 3)

        // 一時停止中は時間がどれだけ進んでも残り時間は減らず終了もしない
        let laterWhilePaused = pauseAt.addingTimeInterval(60 * 60)
        settings.advancePomodoroIfNeeded(now: laterWhilePaused)
        #expect(settings.phase == .active)
        #expect(settings.isPaused)
        let frozenRemaining = settings.pomodoroState.remainingTime(at: laterWhilePaused)
        #expect(abs((frozenRemaining ?? -1) - 15 * 60) < 1e-6)

        // 再開すると残り 15 分から計測と残像エフェクトが復帰する
        settings.togglePauseTransAm(now: laterWhilePaused)
        let resumedEndsAt = laterWhilePaused.addingTimeInterval(15 * 60)
        #expect(settings.phase == .active)
        #expect(!settings.isPaused)
        #expect(settings.isEnabled)
        #expect(settings.pomodoroState == .focus(startedAt: laterWhilePaused, endsAt: resumedEndsAt))
        #expect(visualCount == 4)
        #expect(trackingCount == 4)

        // 残り 15 分が経過すると通常通り 5 分休憩へ移行する
        settings.advancePomodoroIfNeeded(now: resumedEndsAt)
        #expect(settings.isDeactivating)
        #expect(settings.pomodoroState.isRest)
    }

    @Test func deactivatingWhilePausedStartsReverseSequenceFromFrozenRemaining() {
        let settings = TransAmSettings()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        settings.activateTransAm(now: t0)
        settings.finishActivationSequence(now: t0)

        let pauseAt = t0.addingTimeInterval(5 * 60)
        settings.pauseTransAm(now: pauseAt)
        #expect(settings.isPaused)

        let stopAt = pauseAt.addingTimeInterval(120)
        settings.deactivateTransAm(now: stopAt)
        #expect(settings.phase == .deactivating(startedAt: stopAt, fromRemaining: 20 * 60))
        #expect(!settings.isPaused)
        #expect(settings.pomodoroState == .idle)

        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
    }

    @Test(arguments: [
        (1500.0, "25:00.00"),
        (1499.999, "24:59.99"),
        (300.0, "05:00.00"),
        (61.05, "01:01.05"),
        (0.29, "00:00.29"),
        (0.0, "00:00.00"),
        (-3.5, "00:00.00"),
    ])
    func formatsCountdownAsMinutesSecondsCentiseconds(seconds: TimeInterval, expected: String) {
        #expect(TransAmSettings.formatCountdown(seconds) == expected)
    }
}

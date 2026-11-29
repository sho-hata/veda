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
    }

    @Test func activationGoesThroughSequenceBeforeBecomingActive() {
        let settings = TransAmSettings()

        settings.activateTransAm()
        #expect(settings.isActivating)
        #expect(!settings.isEnabled)

        settings.finishActivationSequence()
        #expect(settings.phase == .active)
        #expect(settings.isEnabled)
        #expect(!settings.isActivating)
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
    }

    @Test func isEnabledSetterDrivesPhase() {
        let settings = TransAmSettings()

        settings.isEnabled = true
        #expect(settings.isActivating)

        settings.finishActivationSequence()
        settings.isEnabled = false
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

        #expect(visualCount == 3)
        #expect(trackingCount == 3)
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
}

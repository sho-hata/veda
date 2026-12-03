import AppKit
import Foundation
import Testing

@testable import Veda

@MainActor
struct TransAmKeyboardRouterTests {
    @Test func primaryKeysActivateInStandbyAndTogglePauseWhenActive() {
        let primaryInputs = [
            TransAmKeyboardInput(keyCode: TransAmKeyboardInput.spaceKeyCode, charactersIgnoringModifiers: " "),
            TransAmKeyboardInput(keyCode: TransAmKeyboardInput.returnKeyCode, charactersIgnoringModifiers: "\r"),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.keypadEnterKeyCode,
                charactersIgnoringModifiers: "\u{03}",
                modifierFlags: [.numericPad]
            ),
        ]

        let now = Date(timeIntervalSince1970: 1_700_000_000)

        for input in primaryInputs {
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .standby) == .activate)
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .active) == .togglePause)
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .activating(startedAt: now)) == .ignoreSilently)
            #expect(
                TransAmKeyboardRouter.resolve(
                    input: input,
                    phase: .deactivating(startedAt: now, fromRemaining: 60)
                ) == .ignoreSilently
            )
        }
    }

    @Test func escapeDeactivatesOnlyWhenActive() {
        let escapeInput = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.escapeKeyCode,
            charactersIgnoringModifiers: "\u{1b}"
        )

        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(TransAmKeyboardRouter.resolve(input: escapeInput, phase: .active) == .deactivate)
        #expect(TransAmKeyboardRouter.resolve(input: escapeInput, phase: .standby) == .ignoreSilently)
        #expect(
            TransAmKeyboardRouter.resolve(input: escapeInput, phase: .activating(startedAt: now)) == .ignoreSilently
        )
        #expect(
            TransAmKeyboardRouter.resolve(
                input: escapeInput,
                phase: .deactivating(startedAt: now, fromRemaining: 60)
            ) == .ignoreSilently
        )
    }

    @Test func commandCommaOpensSettingsInAnyPhase() {
        let inputs = [
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.commaKeyCode,
                charactersIgnoringModifiers: ",",
                modifierFlags: [.command]
            ),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.commaKeyCode,
                charactersIgnoringModifiers: "、",
                modifierFlags: [.command]
            ),
        ]

        let now = Date(timeIntervalSince1970: 1_700_000_000)

        for input in inputs {
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .standby) == .openSettings)
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .active) == .openSettings)
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .activating(startedAt: now)) == .openSettings)
            #expect(
                TransAmKeyboardRouter.resolve(
                    input: input,
                    phase: .deactivating(startedAt: now, fromRemaining: 60)
                ) == .openSettings
            )
        }

        let repeatedSettings = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.commaKeyCode,
            charactersIgnoringModifiers: ",",
            modifierFlags: [.command],
            isARepeat: true
        )
        #expect(TransAmKeyboardRouter.resolve(input: repeatedSettings, phase: .standby) == .ignoreSilently)
    }

    @Test func keyRepeatIsSilentlyIgnoredForReservedKeys() {
        let repeatedSpace = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.spaceKeyCode,
            charactersIgnoringModifiers: " ",
            isARepeat: true
        )
        let repeatedEscape = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.escapeKeyCode,
            charactersIgnoringModifiers: "\u{1b}",
            isARepeat: true
        )
        let repeatedUnrelated = TransAmKeyboardInput(
            keyCode: 0,
            charactersIgnoringModifiers: "a",
            isARepeat: true
        )

        #expect(TransAmKeyboardRouter.resolve(input: repeatedSpace, phase: .standby) == .ignoreSilently)
        #expect(TransAmKeyboardRouter.resolve(input: repeatedSpace, phase: .active) == .ignoreSilently)
        #expect(TransAmKeyboardRouter.resolve(input: repeatedEscape, phase: .active) == .ignoreSilently)
        #expect(TransAmKeyboardRouter.resolve(input: repeatedUnrelated, phase: .active) == nil)
    }

    @Test func letterKeysAndUnsupportedModifiedKeysPassThrough() {
        let passThroughInputs = [
            TransAmKeyboardInput(keyCode: 1, charactersIgnoringModifiers: "s"),
            TransAmKeyboardInput(keyCode: 1, charactersIgnoringModifiers: "S", modifierFlags: [.shift]),
            TransAmKeyboardInput(keyCode: 35, charactersIgnoringModifiers: "p"),
            TransAmKeyboardInput(keyCode: 35, charactersIgnoringModifiers: "P", modifierFlags: [.shift]),
            TransAmKeyboardInput(keyCode: TransAmKeyboardInput.commaKeyCode, charactersIgnoringModifiers: ","),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.commaKeyCode,
                charactersIgnoringModifiers: ",",
                modifierFlags: [.command, .shift]
            ),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.spaceKeyCode,
                charactersIgnoringModifiers: " ",
                modifierFlags: [.command]
            ),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.returnKeyCode,
                charactersIgnoringModifiers: "\r",
                modifierFlags: [.option]
            ),
            TransAmKeyboardInput(
                keyCode: TransAmKeyboardInput.escapeKeyCode,
                charactersIgnoringModifiers: "\u{1b}",
                modifierFlags: [.control]
            ),
            TransAmKeyboardInput(keyCode: 0, charactersIgnoringModifiers: "a"),
        ]

        for input in passThroughInputs {
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .standby) == nil)
            #expect(TransAmKeyboardRouter.resolve(input: input, phase: .active) == nil)
        }
    }

    @Test func arrowKeysAndTabMoveNotchSelectionWhileActive() {
        let leftArrow = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.leftArrowKeyCode,
            charactersIgnoringModifiers: "\u{f702}",
            modifierFlags: [.numericPad, .function]
        )
        let rightArrow = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.rightArrowKeyCode,
            charactersIgnoringModifiers: "\u{f703}",
            modifierFlags: [.numericPad, .function]
        )
        let tab = TransAmKeyboardInput(keyCode: TransAmKeyboardInput.tabKeyCode, charactersIgnoringModifiers: "\t")
        let shiftTab = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.tabKeyCode,
            charactersIgnoringModifiers: "\u{19}",
            modifierFlags: [.shift]
        )

        #expect(TransAmKeyboardRouter.resolve(input: leftArrow, phase: .standby) == .ignoreSilently)
        #expect(TransAmKeyboardRouter.resolve(input: rightArrow, phase: .standby) == .ignoreSilently)
        #expect(TransAmKeyboardRouter.resolve(input: tab, phase: .standby) == .ignoreSilently)

        #expect(TransAmKeyboardRouter.resolve(input: leftArrow, phase: .active) == .selectNotchControl(.pause))
        #expect(TransAmKeyboardRouter.resolve(input: rightArrow, phase: .active) == .selectNotchControl(.standby))

        #expect(
            TransAmKeyboardRouter.resolve(input: tab, phase: .active, selectedNotchControl: nil)
                == .selectNotchControl(.pause)
        )
        #expect(
            TransAmKeyboardRouter.resolve(input: shiftTab, phase: .active, selectedNotchControl: nil)
                == .selectNotchControl(.standby)
        )
        #expect(
            TransAmKeyboardRouter.resolve(input: tab, phase: .active, selectedNotchControl: .pause)
                == .selectNotchControl(.standby)
        )
        #expect(
            TransAmKeyboardRouter.resolve(input: tab, phase: .active, selectedNotchControl: .standby)
                == .selectNotchControl(.pause)
        )
    }

    @Test func primaryKeyExecutesSelectedNotchButtonAndClearsSelectionOnDeactivate() {
        let settings = TransAmSettings()
        let space = TransAmKeyboardInput(keyCode: TransAmKeyboardInput.spaceKeyCode, charactersIgnoringModifiers: " ")
        let enter = TransAmKeyboardInput(keyCode: TransAmKeyboardInput.returnKeyCode, charactersIgnoringModifiers: "\r")
        let leftArrow = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.leftArrowKeyCode,
            charactersIgnoringModifiers: "\u{f702}",
            modifierFlags: [.numericPad, .function]
        )
        let rightArrow = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.rightArrowKeyCode,
            charactersIgnoringModifiers: "\u{f703}",
            modifierFlags: [.numericPad, .function]
        )

        settings.activateTransAm()
        #expect(settings.selectedNotchControl == nil)
        settings.finishActivationSequence()
        #expect(settings.selectedNotchControl == .pause)

        // → で STANDBY を選択し、← で PAUSE へ戻してから Enter で一時停止
        if let action = TransAmKeyboardRouter.resolve(
            input: rightArrow,
            phase: settings.phase,
            selectedNotchControl: settings.selectedNotchControl
        ) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.selectedNotchControl == .standby)

        if let action = TransAmKeyboardRouter.resolve(
            input: leftArrow,
            phase: settings.phase,
            selectedNotchControl: settings.selectedNotchControl
        ) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.selectedNotchControl == .pause)

        if let action = TransAmKeyboardRouter.resolve(
            input: enter,
            phase: settings.phase,
            selectedNotchControl: settings.selectedNotchControl
        ) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.isPaused)
        #expect(settings.selectedNotchControl == .pause)

        // → で STANDBY を選択し、Space でスタンバイ復帰＆選択状態リセット
        if let action = TransAmKeyboardRouter.resolve(
            input: rightArrow,
            phase: settings.phase,
            selectedNotchControl: settings.selectedNotchControl
        ) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.selectedNotchControl == .standby)

        if let action = TransAmKeyboardRouter.resolve(
            input: space,
            phase: settings.phase,
            selectedNotchControl: settings.selectedNotchControl
        ) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.isDeactivating)
        #expect(settings.selectedNotchControl == nil)
    }

    @Test func executingResolvedActionsDrivesFullLifecycleAndSettings() {
        let settings = TransAmSettings()
        var openedSettingsCount = 0
        let space = TransAmKeyboardInput(keyCode: TransAmKeyboardInput.spaceKeyCode, charactersIgnoringModifiers: " ")
        let enter = TransAmKeyboardInput(keyCode: TransAmKeyboardInput.returnKeyCode, charactersIgnoringModifiers: "\r")
        let escape = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.escapeKeyCode,
            charactersIgnoringModifiers: "\u{1b}"
        )
        let commandComma = TransAmKeyboardInput(
            keyCode: TransAmKeyboardInput.commaKeyCode,
            charactersIgnoringModifiers: ",",
            modifierFlags: [.command]
        )

        // ⌘, で設定画面オープンコールバックが呼ばれる
        if let action = TransAmKeyboardRouter.resolve(input: commandComma, phase: settings.phase) {
            TransAmKeyboardRouter.execute(action, on: settings) {
                openedSettingsCount += 1
            }
        }
        #expect(openedSettingsCount == 1)

        // スタンバイ -> Space で発動開始
        if let action = TransAmKeyboardRouter.resolve(input: space, phase: settings.phase) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.isActivating)

        // 発動シークエンス完了でアクティブへ
        settings.finishActivationSequence()
        #expect(settings.phase == .active)
        #expect(!settings.isPaused)

        // Enter で一時停止
        if let action = TransAmKeyboardRouter.resolve(input: enter, phase: settings.phase) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.isPaused)
        #expect(!settings.isEnabled)

        // Space で再開
        if let action = TransAmKeyboardRouter.resolve(input: space, phase: settings.phase) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(!settings.isPaused)
        #expect(settings.isEnabled)

        // Esc でスタンバイ復帰シークエンスへ
        if let action = TransAmKeyboardRouter.resolve(input: escape, phase: settings.phase) {
            TransAmKeyboardRouter.execute(action, on: settings)
        }
        #expect(settings.isDeactivating)
        settings.finishDeactivationSequence()
        #expect(settings.phase == .standby)
    }
}

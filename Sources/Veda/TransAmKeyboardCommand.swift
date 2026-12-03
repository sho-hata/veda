import AppKit

/// メインコンソール（バイザー画面）でキーボード入力から解決される操作コマンド
enum TransAmConsoleKeyAction: Equatable {
    /// スタンバイ時にトランザムを発動する
    case activate
    /// トランザム稼働中に一時停止 / 再開を切り替える
    case togglePause
    /// トランザム稼働中にスタンバイへ復帰する
    case deactivate
    /// トランザム稼働中の下部ノッチボタンの選択を切り替える
    case selectNotchControl(TransAmSettings.ActiveNotchControl)
    /// 設定画面（初期セットアップ / 権限設定）を開く
    case openSettings
    /// 予約キーだが現在のフェーズや長押しリピートのため実行せず、ビープ音を鳴らさずに消費する
    case ignoreSilently
}

/// テスト可能なキー入力値（NSEvent から必要最小限の情報を抽出）
struct TransAmKeyboardInput: Equatable {
    static let spaceKeyCode: UInt16 = 49
    static let returnKeyCode: UInt16 = 36
    static let keypadEnterKeyCode: UInt16 = 76
    static let escapeKeyCode: UInt16 = 53
    static let commaKeyCode: UInt16 = 43
    static let tabKeyCode: UInt16 = 48
    static let leftArrowKeyCode: UInt16 = 123
    static let rightArrowKeyCode: UInt16 = 124

    let keyCode: UInt16
    let charactersIgnoringModifiers: String?
    let modifierFlags: NSEvent.ModifierFlags
    let isARepeat: Bool

    init(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags = [],
        isARepeat: Bool = false
    ) {
        self.keyCode = keyCode
        self.charactersIgnoringModifiers = charactersIgnoringModifiers
        self.modifierFlags = modifierFlags
        self.isARepeat = isARepeat
    }

    init(event: NSEvent) {
        self.init(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifierFlags: event.modifierFlags,
            isARepeat: event.isARepeat
        )
    }
}

/// メインコンソールのキーボード入力を現在のトランザム状態に応じてコマンドへ変換するルーター
enum TransAmKeyboardRouter {
    private static let disallowedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
    private static let commandModifierScope: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    private enum ConsoleKey {
        case primary
        case standby
        case moveLeft
        case moveRight
        case cycleSelection
    }

    static func resolve(
        input: TransAmKeyboardInput,
        phase: TransAmSettings.ModePhase,
        selectedNotchControl: TransAmSettings.ActiveNotchControl? = nil
    ) -> TransAmConsoleKeyAction? {
        if isOpenSettingsShortcut(input) {
            return input.isARepeat ? .ignoreSilently : .openSettings
        }

        guard input.modifierFlags.isDisjoint(with: disallowedModifiers) else {
            return nil
        }

        guard let key = classifyKey(input) else {
            return nil
        }

        if input.isARepeat {
            return .ignoreSilently
        }

        switch key {
        case .primary:
            switch phase {
            case .standby:
                return .activate
            case .active:
                return selectedNotchControl == .standby ? .deactivate : .togglePause
            case .activating, .deactivating:
                return .ignoreSilently
            }

        case .standby:
            switch phase {
            case .active:
                return .deactivate
            case .standby, .activating, .deactivating:
                return .ignoreSilently
            }

        case .moveLeft:
            return phase == .active ? .selectNotchControl(.pause) : .ignoreSilently

        case .moveRight:
            return phase == .active ? .selectNotchControl(.standby) : .ignoreSilently

        case .cycleSelection:
            guard phase == .active else { return .ignoreSilently }
            let next: TransAmSettings.ActiveNotchControl =
                switch selectedNotchControl {
                case nil:
                    input.modifierFlags.contains(.shift) ? .standby : .pause
                case .pause:
                    .standby
                case .standby:
                    .pause
                }
            return .selectNotchControl(next)
        }
    }

    static func resolve(
        event: NSEvent,
        phase: TransAmSettings.ModePhase,
        selectedNotchControl: TransAmSettings.ActiveNotchControl? = nil
    ) -> TransAmConsoleKeyAction? {
        guard event.type == .keyDown else { return nil }
        return resolve(
            input: TransAmKeyboardInput(event: event),
            phase: phase,
            selectedNotchControl: selectedNotchControl
        )
    }

    @MainActor
    static func execute(
        _ action: TransAmConsoleKeyAction,
        on settings: TransAmSettings,
        onOpenSettings: (() -> Void)? = nil
    ) {
        switch action {
        case .activate:
            settings.activateTransAm()
        case .togglePause:
            settings.togglePauseTransAm()
        case .deactivate:
            settings.deactivateTransAm()
        case .selectNotchControl(let control):
            settings.selectedNotchControl = control
        case .openSettings:
            onOpenSettings?()
        case .ignoreSilently:
            break
        }
    }

    private static func isOpenSettingsShortcut(_ input: TransAmKeyboardInput) -> Bool {
        guard input.modifierFlags.intersection(commandModifierScope) == [.command] else {
            return false
        }
        return input.keyCode == TransAmKeyboardInput.commaKeyCode
            || input.charactersIgnoringModifiers == ","
            || input.charactersIgnoringModifiers == "、"
    }

    private static func classifyKey(_ input: TransAmKeyboardInput) -> ConsoleKey? {
        let normalizedChar = input.charactersIgnoringModifiers?.lowercased()

        if input.keyCode == TransAmKeyboardInput.spaceKeyCode
            || input.keyCode == TransAmKeyboardInput.returnKeyCode
            || input.keyCode == TransAmKeyboardInput.keypadEnterKeyCode
            || normalizedChar == " "
            || normalizedChar == "\r"
            || normalizedChar == "\u{03}"
        {
            return .primary
        }

        if input.keyCode == TransAmKeyboardInput.escapeKeyCode
            || normalizedChar == "\u{1b}"
        {
            return .standby
        }

        if input.keyCode == TransAmKeyboardInput.leftArrowKeyCode
            || normalizedChar == "\u{f702}"
        {
            return .moveLeft
        }

        if input.keyCode == TransAmKeyboardInput.rightArrowKeyCode
            || normalizedChar == "\u{f703}"
        {
            return .moveRight
        }

        if input.keyCode == TransAmKeyboardInput.tabKeyCode
            || normalizedChar == "\t"
            || normalizedChar == "\u{19}"
        {
            return .cycleSelection
        }

        return nil
    }
}

/// メインコンソール用の NSWindow。
/// フォーカス状態やビープ音に左右されず、Space / Enter / Esc / 矢印 / Tab / ⌘, を安定して処理する。
@MainActor
final class TransAmConsoleWindow: NSWindow {
    var onKeyEvent: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.isARepeat, onKeyEvent?(event) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKeyEvent?(event) == true {
            return
        }
        super.sendEvent(event)
    }
}

/// 設定画面（初期セットアップ / 権限設定）用の NSWindow。Esc キーで安全に閉じられるようにする。
@MainActor
final class VedaOnboardingWindow: NSWindow {
    var onCancelKey: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        if let onCancelKey {
            onCancelKey()
        } else {
            super.cancelOperation(sender)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isPlainEscape(event) {
            if !event.isARepeat {
                onCancelKey?()
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if isPlainEscape(event) {
            if !event.isARepeat {
                onCancelKey?()
            }
            return
        }
        super.sendEvent(event)
    }

    private func isPlainEscape(_ event: NSEvent) -> Bool {
        event.type == .keyDown
            && (event.keyCode == TransAmKeyboardInput.escapeKeyCode
                || event.charactersIgnoringModifiers == "\u{1b}")
            && event.modifierFlags.isDisjoint(with: [.command, .control, .option])
    }
}

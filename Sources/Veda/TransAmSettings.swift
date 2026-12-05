import AppKit
import CoreGraphics
import Foundation
import Observation
@preconcurrency import ScreenCaptureKit

@MainActor
@Observable
final class TransAmSettings {
    static let defaultPomodoroFocusDuration: TimeInterval = 25 * 60
    static let defaultPomodoroBreakDuration: TimeInterval = 5 * 60
    static let deactivationSequenceDuration: TimeInterval = 0.62

    enum ModePhase: Equatable {
        case standby
        case activating(startedAt: Date)
        case active
        case deactivating(startedAt: Date, fromRemaining: TimeInterval)
    }

    /// ポモドーロのタイマーが満了したときに発火するイベント（手動のスタンバイ復帰では発火しない）
    enum PomodoroEvent: Equatable {
        case focusEnded
        case restEnded
    }

    enum ActiveNotchControl: Equatable {
        case pause
        case standby
    }

    enum PomodoroState: Equatable {
        case idle
        case focus(startedAt: Date, endsAt: Date)
        case pausedFocus(remaining: TimeInterval)
        case rest(startedAt: Date, endsAt: Date)

        var endsAt: Date? {
            switch self {
            case .idle, .pausedFocus:
                nil
            case .focus(_, let endsAt), .rest(_, let endsAt):
                endsAt
            }
        }

        var isFocus: Bool {
            if case .focus = self { return true }
            return false
        }

        var isPaused: Bool {
            if case .pausedFocus = self { return true }
            return false
        }

        var isRest: Bool {
            if case .rest = self { return true }
            return false
        }

        func remainingTime(at now: Date) -> TimeInterval? {
            switch self {
            case .idle:
                nil
            case .pausedFocus(let remaining):
                max(0.0, remaining)
            case .focus(_, let endsAt), .rest(_, let endsAt):
                max(0.0, endsAt.timeIntervalSince(now))
            }
        }
    }

    /// 現在のトランザム状態（スタンバイ / 発動シークエンス中 / 稼働中）
    var phase: ModePhase = .standby {
        didSet {
            if phase == .active {
                if oldValue != .active {
                    selectedNotchControl = .pause
                }
            } else {
                selectedNotchControl = nil
            }
            onVisualChange?()
            onTrackingStateChange?()
        }
    }

    /// トランザム稼働中の下部ノッチボタンのキーボード選択状態（矢印キー / Tab で移動）
    var selectedNotchControl: ActiveNotchControl?

    /// ポモドーロ計測状態（待機 / 25分トランザム集中 / 5分ノーマル休憩）
    private(set) var pomodoroState: PomodoroState = .idle

    /// ポモドーロの集中時間（デフォルト 25 分）
    var pomodoroFocusDuration: TimeInterval = TransAmSettings.defaultPomodoroFocusDuration

    /// ポモドーロの休憩時間（デフォルト 5 分）
    var pomodoroBreakDuration: TimeInterval = TransAmSettings.defaultPomodoroBreakDuration

    @ObservationIgnored
    private nonisolated(unsafe) var pomodoroTimerTask: Task<Void, Never>?

    deinit {
        pomodoroTimerTask?.cancel()
    }

    /// 残像エフェクトが有効かどうか（トランザム稼働中かつ一時停止中でない場合のみ ON）
    var isEnabled: Bool {
        get { phase == .active && !isPaused }
        set {
            if newValue {
                if isPaused {
                    resumeTransAm()
                } else {
                    activateTransAm()
                }
            } else {
                deactivateTransAm()
            }
        }
    }

    /// トランザム一時停止中かどうか
    var isPaused: Bool {
        phase == .active && pomodoroState.isPaused
    }

    /// 発動シークエンス再生中かどうか
    var isActivating: Bool {
        if case .activating = phase { return true }
        return false
    }

    /// 解除（スタンバイ復帰）シークエンス再生中かどうか
    var isDeactivating: Bool {
        if case .deactivating = phase { return true }
        return false
    }

    /// 他のアプリのウィンドウ移動にもトランザム残像を適用するか
    var includeOtherApps: Bool = true {
        didSet {
            onVisualChange?()
            onTrackingStateChange?()
        }
    }

    /// 画面収録権限（システム設定のトグル）が付与されているか
    var hasScreenCapturePermission: Bool = false

    /// ScreenCaptureKit の直接アクセス許可（macOS 15+ のプライベートウィンドウピッカーバイパス許可ダイアログ）まで承認済みか
    var isDirectCaptureAuthorized: Bool = false

    /// 現在、直接アクセス許可ダイアログの応答待ちか
    var isRequestingScreenCapture: Bool = false

    /// このセッション中にシステム設定の画面収録ペインを開いたか（再起動ボタン表示用）
    var hasRequestedScreenCaptureInSession: Bool = false

    /// このセッション中に直接アクセス許可の自動プロンプトを既に試行したか（キャンセル時の無限ループ防止）
    var hasAutoAttemptedDirectAuthInSession: Bool = false

    /// 実画面キャプチャ（他アプリのトランザム実画面残像）が即座に使える完全許可状態か
    var isScreenCaptureReady: Bool {
        hasScreenCapturePermission && isDirectCaptureAuthorized
    }

    /// 初回セットアップ（オンボーディング）を完了したか
    private static let onboardingCompletedKey = "com.sho-hata.veda.onboardingCompleted.v1"
    private static let directCaptureAuthorizedKey = "com.sho-hata.veda.directCaptureAuthorized.v1"

    var hasCompletedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: Self.onboardingCompletedKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.onboardingCompletedKey) }
    }

    /// 残像の持続時間（秒）: 0.2s 〜 1.2s
    var fadeDuration: Double = 0.42 {
        didSet { onVisualChange?() }
    }

    /// 残像の生成間隔（ミリ秒）: 16ms 〜 100ms
    var spawnIntervalMs: Double = 26.0 {
        didSet { onVisualChange?() }
    }

    /// 他アプリ用の残像生成間隔（ミリ秒）
    /// 60Hz ポーリング（16.67ms 周期）上で 4 tick（約 66.7ms）ごとに安定発火させ、Veda 本体の残像感に揃える
    var externalSpawnIntervalMs: Double = 58.0 {
        didSet { onVisualChange?() }
    }

    /// 発光強度: 0.2 〜 1.5
    var glowIntensity: Double = 0.85 {
        didSet { onVisualChange?() }
    }

    /// 残像を生成する最低移動距離（pt）
    let minimumMoveDistance: CGFloat = 10.0

    /// 他アプリ用の残像を生成する最低移動距離（pt）
    let externalMinimumMoveDistance: CGFloat = 28.0

    /// 縮小時に残像を生成する最低サイズ変化量（pt）
    let minimumShrinkDelta: CGFloat = 8.0

    /// 他アプリ用の縮小時に残像を生成する最低サイズ変化量（pt）
    let externalMinimumShrinkDelta: CGFloat = 18.0

    /// 現在オーバーレイ上に存在する残像レイヤー数（デバッグ・確認用）
    var activeAfterimageCount: Int = 0

    /// UIや発光設定の変更時にスナップショットキャッシュを無効化するためのコールバック
    @ObservationIgnored
    var onVisualChange: (@MainActor () -> Void)?

    /// 外部ウィンドウ監視の開始/停止を同期するためのコールバック
    @ObservationIgnored
    var onTrackingStateChange: (@MainActor () -> Void)?

    /// 集中・休憩の満了を通知するためのコールバック
    @ObservationIgnored
    var onPomodoroEvent: (@MainActor (PomodoroEvent) -> Void)?

    var spawnIntervalSeconds: TimeInterval {
        spawnIntervalMs / 1000.0
    }

    var externalSpawnIntervalSeconds: TimeInterval {
        externalSpawnIntervalMs / 1000.0
    }

    func activateTransAm(now: Date = Date()) {
        guard phase == .standby else { return }
        cancelPomodoroSchedule()
        if pomodoroState != .idle {
            pomodoroState = .idle
        }
        phase = .activating(startedAt: now)
    }

    func finishActivationSequence(now: Date = Date()) {
        guard case .activating = phase else { return }
        let focusDuration = max(0.0, pomodoroFocusDuration)
        let endsAt = now.addingTimeInterval(focusDuration)
        pomodoroState = .focus(startedAt: now, endsAt: endsAt)
        phase = .active
        schedulePomodoroExpiration(for: endsAt, now: now)
    }

    func pauseTransAm(now: Date = Date()) {
        guard phase == .active, case .focus(_, let endsAt) = pomodoroState else { return }
        let remaining = max(0.0, endsAt.timeIntervalSince(now))
        if remaining <= 0.0 {
            advancePomodoroIfNeeded(now: now)
            return
        }
        cancelPomodoroSchedule()
        pomodoroState = .pausedFocus(remaining: remaining)
        onVisualChange?()
        onTrackingStateChange?()
    }

    func resumeTransAm(now: Date = Date()) {
        guard phase == .active, case .pausedFocus(let remaining) = pomodoroState else { return }
        let clampedRemaining = max(0.0, remaining)
        let endsAt = now.addingTimeInterval(clampedRemaining)
        pomodoroState = .focus(startedAt: now, endsAt: endsAt)
        schedulePomodoroExpiration(for: endsAt, now: now)
        onVisualChange?()
        onTrackingStateChange?()
    }

    func togglePauseTransAm(now: Date = Date()) {
        if isPaused {
            resumeTransAm(now: now)
        } else {
            pauseTransAm(now: now)
        }
    }

    func deactivateTransAm(now: Date = Date()) {
        let remaining = pomodoroState.remainingTime(at: now) ?? 0.0
        cancelPomodoroSchedule()
        pomodoroState = .idle

        switch phase {
        case .active:
            phase = .deactivating(startedAt: now, fromRemaining: remaining)
        case .activating:
            phase = .standby
        case .standby, .deactivating:
            break
        }
    }

    func finishDeactivationSequence() {
        guard case .deactivating = phase else { return }
        phase = .standby
    }

    /// 残り時間が 0 に達していた場合、ポモドーロのフェーズ（25分集中 → 5分休憩 → 待機）を進める。
    func advancePomodoroIfNeeded(now: Date = Date()) {
        if case .deactivating(let startedAt, _) = phase,
            now.timeIntervalSince(startedAt) >= Self.deactivationSequenceDuration
        {
            phase = .standby
        }

        switch pomodoroState {
        case .idle, .pausedFocus:
            return

        case .focus(_, let focusEndsAt):
            guard phase == .active, now >= focusEndsAt else { return }
            let breakDuration = max(0.0, pomodoroBreakDuration)
            let restEndsAt = focusEndsAt.addingTimeInterval(breakDuration)
            if now >= restEndsAt {
                cancelPomodoroSchedule()
                pomodoroState = .idle
                phase = .deactivating(startedAt: now, fromRemaining: 0.0)
                // スリープ等で休憩まで満了済みなら、次の集中を促す通知だけを出す
                onPomodoroEvent?(.restEnded)
            } else {
                pomodoroState = .rest(startedAt: focusEndsAt, endsAt: restEndsAt)
                phase = .deactivating(startedAt: now, fromRemaining: 0.0)
                schedulePomodoroExpiration(for: restEndsAt, now: now)
                onPomodoroEvent?(.focusEnded)
            }

        case .rest(_, let restEndsAt):
            guard now >= restEndsAt else { return }
            cancelPomodoroSchedule()
            pomodoroState = .idle
            onVisualChange?()
            onPomodoroEvent?(.restEnded)
        }
    }

    /// 残り秒数を `MM:SS.mm`（10ミリ秒単位・2桁）へ整形する
    static func formatCountdown(_ remainingSeconds: TimeInterval) -> String {
        let clamped = max(0.0, remainingSeconds)
        let totalCentiseconds = Int((clamped * 100.0 + 1e-9).rounded(.down))
        let minutes = totalCentiseconds / 6000
        let seconds = (totalCentiseconds / 100) % 60
        let centiseconds = totalCentiseconds % 100
        return String(format: "%02d:%02d.%02d", minutes, seconds, centiseconds)
    }

    private func schedulePomodoroExpiration(for endsAt: Date, now: Date) {
        cancelPomodoroSchedule()
        let initialDelay = max(0.0, endsAt.timeIntervalSince(now))
        pomodoroTimerTask = Task { @MainActor [weak self] in
            var delay = initialDelay
            while !Task.isCancelled {
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard !Task.isCancelled, let self else { return }
                let current = Date()
                if current >= endsAt {
                    self.advancePomodoroIfNeeded(now: current)
                    return
                }
                delay = max(0.005, endsAt.timeIntervalSince(current))
            }
        }
    }

    private func cancelPomodoroSchedule() {
        pomodoroTimerTask?.cancel()
        pomodoroTimerTask = nil
    }

    func refreshScreenCapturePermission() {
        let granted = CGPreflightScreenCaptureAccess()
        hasScreenCapturePermission = granted
        if granted {
            if UserDefaults.standard.bool(forKey: Self.directCaptureAuthorizedKey) {
                isDirectCaptureAuthorized = true
            }
        } else {
            isDirectCaptureAuthorized = false
            UserDefaults.standard.set(false, forKey: Self.directCaptureAuthorizedKey)
        }
    }

    /// システム設定の画面収録トグルを促す（未許可時）
    func requestScreenCapturePermission() {
        hasRequestedScreenCaptureInSession = true
        let granted = CGRequestScreenCaptureAccess()
        hasScreenCapturePermission = granted
        if granted {
            Task { @MainActor in
                await authorizeDirectScreenCapture()
            }
            return
        }
        // システムの初回ダイアログとフォーカスが競合しないよう少しずらして確実に「画面収録」リストを開く
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            AppInstallHelper.openScreenCaptureSettings()
        }
    }

    /// macOS 15+ の ScreenCaptureKit 直接アクセス許可ダイアログ（「許可」/「システム設定を開く」）を
    /// セットアップ内で明示的に発火・ハンドリングし、承認完了を確定する。
    func authorizeDirectScreenCapture() async {
        guard !isRequestingScreenCapture else { return }
        isRequestingScreenCapture = true
        defer { isRequestingScreenCapture = false }

        do {
            _ = try await SCShareableContent.excludingDesktopWindows(
                true,
                onScreenWindowsOnly: true
            )
            hasScreenCapturePermission = true
            isDirectCaptureAuthorized = true
            UserDefaults.standard.set(true, forKey: Self.directCaptureAuthorizedKey)
        } catch {
            hasRequestedScreenCaptureInSession = true
            isDirectCaptureAuthorized = false
            UserDefaults.standard.set(false, forKey: Self.directCaptureAuthorizedKey)
            hasScreenCapturePermission = CGPreflightScreenCaptureAccess()
        }
    }

    /// システム設定トグルが ON になった直後（再起動直後やアプリ復帰時）に、
    /// ユーザーが押し忘れないよう直接アクセス許可ダイアログを自動で 1 回だけ発火する。
    func triggerAutoDirectCaptureAuthIfNeeded() {
        guard hasScreenCapturePermission,
            !isDirectCaptureAuthorized,
            !isRequestingScreenCapture,
            !hasAutoAttemptedDirectAuthInSession
        else {
            return
        }
        hasAutoAttemptedDirectAuthInSession = true
        Task { @MainActor in
            // ウィンドウ表示直後のフォーカス安定をわずかに待ってから表示
            try? await Task.sleep(for: .milliseconds(250))
            await authorizeDirectScreenCapture()
        }
    }

    /// 実行中に権限が拒否・失効（月次再確認など）されたときに再許可待ちへ戻し、バックグラウンド連打を防ぐ。
    func markDirectCaptureNeedsAuthorization() {
        isDirectCaptureAuthorized = false
        UserDefaults.standard.set(false, forKey: Self.directCaptureAuthorizedKey)
        hasScreenCapturePermission = CGPreflightScreenCaptureAccess()
    }
}

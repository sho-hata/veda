import AppKit
import SwiftUI

@main
@MainActor
final class VedaAppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let settings = TransAmSettings()
    private let snapshotRenderer = SnapshotRenderer()
    private let missionControlMonitor = MissionControlMonitor()
    private let pomodoroNotifier = PomodoroNotifier()
    private lazy var overlayManager = OverlayManager(
        settings: settings,
        snapshotRenderer: snapshotRenderer,
        missionControlMonitor: missionControlMonitor
    )
    private lazy var externalWindowTracker = ExternalWindowTracker(
        settings: settings,
        snapshotRenderer: snapshotRenderer,
        overlayManager: overlayManager,
        missionControlMonitor: missionControlMonitor
    )

    private var mainWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var onboardingCloseObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    static func main() {
        let app = NSApplication.shared
        let delegate = VedaAppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()

        settings.onVisualChange = { [weak self] in
            self?.snapshotRenderer.invalidateCache()
        }
        settings.onTrackingStateChange = { [weak self] in
            self?.externalWindowTracker.syncRunningState()
        }
        settings.onPomodoroEvent = { [weak self] event in
            self?.pomodoroNotifier.post(event)
        }
        pomodoroNotifier.start()

        let window = createMainWindow()
        self.mainWindow = window

        settings.refreshScreenCapturePermission()

        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate()

        missionControlMonitor.start()
        overlayManager.attach(to: window)
        externalWindowTracker.syncRunningState()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.settings.advancePomodoroIfNeeded()
            }
        }

        if shouldShowOnboardingOnLaunch() {
            presentOnboardingWindow()
        }

        print(
            "Veda launched:",
            "window=\(window.frame)",
            "scale=\(window.backingScaleFactor)",
            "screenCapture=\(settings.hasScreenCapturePermission)",
            "install=\(AppInstallHelper.currentInstallState())"
        )
        fflush(stdout)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        settings.advancePomodoroIfNeeded()
        settings.refreshScreenCapturePermission()
        settings.triggerAutoDirectCaptureAuthIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let onboardingCloseObserver {
            NotificationCenter.default.removeObserver(onboardingCloseObserver)
            self.onboardingCloseObserver = nil
        }
        externalWindowTracker.stop()
        overlayManager.detach()
        missionControlMonitor.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func createMainWindow() -> NSWindow {
        let contentView = ControlView(
            settings: settings,
            onOpenSetup: { [weak self] in
                self?.presentOnboardingWindow()
            }
        )
        let hostingView = NSHostingView(rootView: contentView)

        let window = TransAmConsoleWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 508),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 440, height: 260)
        window.title = "Veda — Trans-Am"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isRestorable = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.backgroundColor = NSColor(calibratedRed: 0.008, green: 0.025, blue: 0.016, alpha: 1.0)
        window.contentView = hostingView
        window.onKeyEvent = { [weak self] event in
            guard let self,
                let action = TransAmKeyboardRouter.resolve(
                    event: event,
                    phase: self.settings.phase,
                    selectedNotchControl: self.settings.selectedNotchControl
                )
            else {
                return false
            }
            TransAmKeyboardRouter.execute(
                action,
                on: self.settings,
                onOpenSettings: { [weak self] in
                    self?.presentOnboardingWindow()
                }
            )
            return true
        }
        return window
    }

    private func shouldShowOnboardingOnLaunch() -> Bool {
        let installState = AppInstallHelper.currentInstallState()
        if installState.requiresInstallAttention {
            return true
        }
        if !settings.hasCompletedOnboarding {
            return true
        }
        return false
    }

    private func presentOnboardingWindow() {
        if let existing = onboardingWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }

        let onboardingView = OnboardingView(
            settings: settings,
            onContinue: { [weak self] in
                self?.closeOnboardingWindow()
            }
        )
        let hostingView = NSHostingView(rootView: onboardingView)

        let showInstallStep = !AppInstallHelper.currentInstallState().isInstalled
        let onboardingHeight = OnboardingView.preferredWindowHeight(
            showInstallStep: showInstallStep,
            isScreenCaptureReady: settings.isScreenCaptureReady
        )

        let window = VedaOnboardingWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: onboardingHeight),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Veda"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.level = .floating
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(calibratedRed: 0.012, green: 0.042, blue: 0.028, alpha: 1.0)
        window.contentView = hostingView
        window.onCancelKey = { [weak self] in
            guard let self else { return }
            self.settings.hasCompletedOnboarding = true
            self.closeOnboardingWindow()
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        if let onboardingCloseObserver {
            NotificationCenter.default.removeObserver(onboardingCloseObserver)
            self.onboardingCloseObserver = nil
        }

        onboardingCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let observer = self.onboardingCloseObserver {
                    NotificationCenter.default.removeObserver(observer)
                    self.onboardingCloseObserver = nil
                }
                self.onboardingWindow = nil
                self.mainWindow?.makeKeyAndOrderFront(nil)
            }
        }

        self.onboardingWindow = window
    }

    private func closeOnboardingWindow() {
        onboardingWindow?.close()
        onboardingWindow = nil
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        let setupItem = NSMenuItem(
            title: "初期セットアップ / 権限設定...",
            action: #selector(openOnboardingMenu(_:)),
            keyEquivalent: ","
        )
        setupItem.target = self
        appMenu.addItem(setupItem)

        let installItem = NSMenuItem(
            title: "Applications へインストール...",
            action: #selector(installToApplicationsMenu(_:)),
            keyEquivalent: ""
        )
        installItem.target = self
        appMenu.addItem(installItem)

        let screenCaptureItem = NSMenuItem(
            title: "実画面を許可",
            action: #selector(requestScreenCapturePermission(_:)),
            keyEquivalent: ""
        )
        screenCaptureItem.target = self
        appMenu.addItem(screenCaptureItem)
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Veda を隠す",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthersItem = NSMenuItem(
            title: "ほかを隠す",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)
        appMenu.addItem(
            withTitle: "すべてを表示",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Veda を終了",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu

        let transAmMenuItem = NSMenuItem()
        mainMenu.addItem(transAmMenuItem)

        let transAmMenu = NSMenu(title: "トランザム")
        let primaryActionItem = NSMenuItem(
            title: "トランザム起動",
            action: #selector(performPrimaryTransAmAction(_:)),
            keyEquivalent: " "
        )
        primaryActionItem.keyEquivalentModifierMask = []
        primaryActionItem.target = self
        transAmMenu.addItem(primaryActionItem)

        let standbyItem = NSMenuItem(
            title: "スタンバイへ復帰",
            action: #selector(returnToStandbyMenu(_:)),
            keyEquivalent: "\u{1b}"
        )
        standbyItem.keyEquivalentModifierMask = []
        standbyItem.target = self
        transAmMenu.addItem(standbyItem)
        transAmMenuItem.submenu = transAmMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)

        let windowMenu = NSMenu(title: "ウィンドウ")
        windowMenu.addItem(
            withTitle: "閉じる",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        windowMenu.addItem(
            withTitle: "しまう",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenu.addItem(
            withTitle: "拡大/縮小",
            action: #selector(NSWindow.performZoom(_:)),
            keyEquivalent: ""
        )
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            withTitle: "すべてを手前に移動",
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func performPrimaryTransAmAction(_ sender: Any?) {
        let isKeyEvent = NSApp.currentEvent?.type == .keyDown
        if isKeyEvent, NSApp.currentEvent?.isARepeat == true {
            return
        }
        guard mainWindow?.isKeyWindow == true else { return }

        switch settings.phase {
        case .standby:
            settings.activateTransAm()
        case .active:
            if isKeyEvent, settings.selectedNotchControl == .standby {
                settings.deactivateTransAm()
            } else {
                settings.togglePauseTransAm()
            }
        case .activating, .deactivating:
            break
        }
    }

    @objc private func returnToStandbyMenu(_ sender: Any?) {
        if NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.isARepeat == true {
            return
        }
        guard mainWindow?.isKeyWindow == true, settings.phase == .active else { return }
        settings.deactivateTransAm()
    }

    @objc private func openOnboardingMenu(_ sender: Any?) {
        if NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.isARepeat == true {
            return
        }
        presentOnboardingWindow()
    }

    @objc private func installToApplicationsMenu(_ sender: Any?) {
        do {
            let destinationURL = try AppInstallHelper.copyToApplications()
            GNParticleRingEffectController.play(centeredOn: onboardingWindow ?? mainWindow) {
                AppInstallHelper.launchInstalledAppAndTerminate(at: destinationURL)
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    @objc private func requestScreenCapturePermission(_ sender: Any?) {
        settings.requestScreenCapturePermission()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(performPrimaryTransAmAction(_:)) {
            switch settings.phase {
            case .standby:
                menuItem.title = "トランザム起動"
                return mainWindow?.isKeyWindow == true
            case .active:
                menuItem.title = settings.isPaused ? "再開" : "一時停止"
                return mainWindow?.isKeyWindow == true
            case .activating, .deactivating:
                menuItem.title = "トランザム起動"
                return false
            }
        }
        if menuItem.action == #selector(returnToStandbyMenu(_:)) {
            return mainWindow?.isKeyWindow == true && settings.phase == .active
        }
        if menuItem.action == #selector(requestScreenCapturePermission(_:)) {
            settings.refreshScreenCapturePermission()
            let ready = settings.isScreenCaptureReady
            menuItem.state = ready ? .on : .off
            return !ready
        }
        if menuItem.action == #selector(installToApplicationsMenu(_:)) {
            let state = AppInstallHelper.currentInstallState()
            menuItem.state = state.isInstalled ? .on : .off
            return AppInstallHelper.isAppBundle && !state.isInstalled
        }
        return true
    }
}

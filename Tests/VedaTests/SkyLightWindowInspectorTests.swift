import AppKit
import CoreGraphics
import Testing

@testable import Veda

struct SkyLightWindowMetadataTests {
    @Test func standardTopLevelWindowIsIncluded() {
        let chromeMain = SkyLightWindowMetadata(
            windowID: 58156,
            parentID: 0,
            attributes: 0x3,
            tags: 0x0300_0001_0008_2401
        )
        #expect(chromeMain.isDocumentWindow)
        #expect(!chromeMain.isTransient)
        #expect(!chromeMain.isNonActivating)
        #expect(!chromeMain.ignoresCycle)
        #expect(!chromeMain.isAttachedChildOrPopup)
        #expect(chromeMain.isStandardTopLevelWindow)
    }

    @Test func chromeOmniboxSearchPopupIsExcluded() {
        let chromeOmnibox = SkyLightWindowMetadata(
            windowID: 58177,
            parentID: 0,
            attributes: 0x1,
            tags: 0x0000_0001_400C_0402
        )
        #expect(!chromeOmnibox.isDocumentWindow)
        #expect(chromeOmnibox.isTransient)
        #expect(chromeOmnibox.ignoresCycle)
        #expect(chromeOmnibox.isAttachedChildOrPopup)
        #expect(!chromeOmnibox.isStandardTopLevelWindow)
    }

    @Test func childWindowWithParentIsExcluded() {
        let childWindow = SkyLightWindowMetadata(
            windowID: 60193,
            parentID: 60192,
            attributes: 0x3,
            tags: SkyLightWindowMetadata.documentWindowTag
        )
        #expect(!childWindow.isStandardTopLevelWindow)
    }

    @Test func nonActivatingPanelIsExcluded() {
        let panel = SkyLightWindowMetadata(
            windowID: 59806,
            parentID: 0,
            attributes: 0x1,
            tags: SkyLightWindowMetadata.documentWindowTag | SkyLightWindowMetadata.nonActivatingTag
        )
        #expect(panel.isNonActivating)
        #expect(!panel.isStandardTopLevelWindow)
    }

    @Test func ignoresCycleWindowIsExcluded() {
        let popup = SkyLightWindowMetadata(
            windowID: 60212,
            parentID: 0,
            attributes: 0x3,
            tags: SkyLightWindowMetadata.documentWindowTag | SkyLightWindowMetadata.ignoresCycleTag
        )
        #expect(popup.ignoresCycle)
        #expect(!popup.isStandardTopLevelWindow)
    }

    @Test func transientWindowIsExcluded() {
        let transient = SkyLightWindowMetadata(
            windowID: 60211,
            parentID: 0,
            attributes: 0x3,
            tags: SkyLightWindowMetadata.transientWindowTag
        )
        #expect(transient.isTransient)
        #expect(!transient.isStandardTopLevelWindow)
    }

    @Test func attachedChildOrPopupTagIsExcludedEvenWhenDetached() {
        let detachedPopup = SkyLightWindowMetadata(
            windowID: 60222,
            parentID: 0,
            attributes: 0x3,
            tags: SkyLightWindowMetadata.documentWindowTag | SkyLightWindowMetadata.attachedChildOrPopupTag
        )
        #expect(detachedPopup.isAttachedChildOrPopup)
        #expect(!detachedPopup.isStandardTopLevelWindow)
    }

    @Test func nonDocumentServiceWindowIsExcluded() {
        let autoFill = SkyLightWindowMetadata(
            windowID: 53706,
            parentID: 0,
            attributes: 0x1,
            tags: 0x0000_2041_0008_0400
        )
        #expect(!autoFill.isDocumentWindow)
        #expect(!autoFill.isStandardTopLevelWindow)
    }
}

@MainActor
struct SkyLightWindowInspectorLiveTests {
    @Test func inspectorDistinguishesMainWindowFromSearchPopupsAndChildWindows() {
        let inspector = SkyLightWindowInspector()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let mainWindow = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 400, height: 300),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        // close() で解放させると ARC の解放と二重になりクラッシュする
        mainWindow.isReleasedWhenClosed = false
        mainWindow.orderFront(nil)

        let omniboxLikePopup = NSWindow(
            contentRect: NSRect(x: 120, y: 200, width: 320, height: 140),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        omniboxLikePopup.isReleasedWhenClosed = false
        omniboxLikePopup.collectionBehavior = [.transient, .ignoresCycle]
        mainWindow.addChildWindow(omniboxLikePopup, ordered: .above)

        let nonActivatingSearchPanel = NSPanel(
            contentRect: NSRect(x: 130, y: 160, width: 280, height: 90),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        nonActivatingSearchPanel.isReleasedWhenClosed = false
        nonActivatingSearchPanel.orderFront(nil)

        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        defer {
            mainWindow.removeChildWindow(omniboxLikePopup)
            omniboxLikePopup.close()
            nonActivatingSearchPanel.close()
            mainWindow.close()
        }

        let mainID = CGWindowID(mainWindow.windowNumber)
        let popupID = CGWindowID(omniboxLikePopup.windowNumber)
        let panelID = CGWindowID(nonActivatingSearchPanel.windowNumber)

        guard let metadata = inspector.inspect(windowIDs: [mainID, popupID, panelID]) else {
            return
        }

        #expect(metadata[mainID]?.isStandardTopLevelWindow == true)
        #expect(metadata[popupID]?.isStandardTopLevelWindow == false)
        #expect(metadata[panelID]?.isStandardTopLevelWindow == false)
    }
}

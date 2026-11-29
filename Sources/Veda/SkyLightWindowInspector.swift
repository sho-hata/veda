import CoreGraphics
import Darwin
import Foundation

private typealias SLSMainConnectionIDFn = @convention(c) () -> Int32
private typealias SLSWindowQueryWindowsFn = @convention(c) (Int32, CFArray, Int32) -> Unmanaged<CFTypeRef>?
private typealias SLSWindowQueryResultCopyWindowsFn = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
private typealias SLSWindowIteratorAdvanceFn = @convention(c) (CFTypeRef) -> Bool
private typealias SLSWindowIteratorGetWindowIDFn = @convention(c) (CFTypeRef) -> CGWindowID
private typealias SLSWindowIteratorGetParentIDFn = @convention(c) (CFTypeRef) -> CGWindowID
private typealias SLSWindowIteratorGetAttributesFn = @convention(c) (CFTypeRef) -> UInt32
private typealias SLSWindowIteratorGetTagsFn = @convention(c) (CFTypeRef) -> UInt64

/// SkyLight WindowServer から取得したウィンドウのメタデータ。
/// 通常のトップレベルアプリウィンドウと、検索窓ポップアップ（Chrome Omnibox 等）・
/// 子ウィンドウ・ポップオーバー・シート・一時オーバーレイを判別するために使用する。
struct SkyLightWindowMetadata: Sendable, Equatable {
    let windowID: CGWindowID
    let parentID: CGWindowID
    let attributes: UInt32
    let tags: UInt64

    /// 通常の管理対象ドキュメント／アプリウィンドウ（kCGSDocumentWindowTagBit）
    static let documentWindowTag: UInt64 = 0x0000_0000_0000_0001
    /// 一時的ウィンドウ（NSWindow.CollectionBehavior.transient / シート / ポップアップ等）
    static let transientWindowTag: UInt64 = 0x0000_0000_0000_0002
    /// 非アクティブ化パネル（NSPanel.StyleMask.nonactivatingPanel）
    static let nonActivatingTag: UInt64 = 0x0000_0000_0001_0000
    /// ウィンドウ切替対象外（NSWindow.CollectionBehavior.ignoresCycle / 補助ポップアップ / 子ウィンドウ）
    static let ignoresCycleTag: UInt64 = 0x0000_0000_0004_0000
    /// 親ウィンドウに紐づく子ウィンドウ・ポップオーバー・検索窓ポップアップ系タグ
    static let attachedChildOrPopupTag: UInt64 = 0x0000_0000_4000_0000

    var isDocumentWindow: Bool {
        (tags & Self.documentWindowTag) != 0
    }

    var isTransient: Bool {
        (tags & Self.transientWindowTag) != 0
    }

    var isNonActivating: Bool {
        (tags & Self.nonActivatingTag) != 0
    }

    var ignoresCycle: Bool {
        (tags & Self.ignoresCycleTag) != 0
    }

    var isAttachedChildOrPopup: Bool {
        (tags & Self.attachedChildOrPopupTag) != 0
    }

    /// 通常の独立したトップレベルアプリウィンドウかどうかを判定する。
    var isStandardTopLevelWindow: Bool {
        parentID == 0
            && isDocumentWindow
            && !isTransient
            && !isNonActivating
            && !ignoresCycle
            && !isAttachedChildOrPopup
    }
}

/// SkyLight.framework のウィンドウクエリ API を使って、対象ウィンドウ群の親 ID・属性・タグを一括取得するインスペクタ。
@MainActor
final class SkyLightWindowInspector {
    private struct API {
        let connectionID: Int32
        let queryWindows: SLSWindowQueryWindowsFn
        let resultCopyWindows: SLSWindowQueryResultCopyWindowsFn
        let iteratorAdvance: SLSWindowIteratorAdvanceFn
        let iteratorGetWindowID: SLSWindowIteratorGetWindowIDFn
        let iteratorGetParentID: SLSWindowIteratorGetParentIDFn
        let iteratorGetAttributes: SLSWindowIteratorGetAttributesFn
        let iteratorGetTags: SLSWindowIteratorGetTagsFn
    }

    nonisolated(unsafe) private var frameworkHandle: UnsafeMutableRawPointer?
    private var api: API?

    init() {
        loadSkyLightAPI()
    }

    deinit {
        if let frameworkHandle {
            dlclose(frameworkHandle)
        }
    }

    /// 指定したウィンドウ ID 群の SkyLight メタデータを一括取得する。
    /// SkyLight API が利用できない環境では `nil` を返し、呼び出し側でフォールバック可能にする。
    func inspect(windowIDs: [CGWindowID]) -> [CGWindowID: SkyLightWindowMetadata]? {
        guard let api else { return nil }
        guard !windowIDs.isEmpty else { return [:] }

        let idNumbers = windowIDs.map { NSNumber(value: $0) } as CFArray
        guard let queryRef = api.queryWindows(api.connectionID, idNumbers, 0)?.takeRetainedValue(),
            let iteratorRef = api.resultCopyWindows(queryRef)?.takeRetainedValue()
        else {
            return nil
        }

        var metadataByID: [CGWindowID: SkyLightWindowMetadata] = [:]
        metadataByID.reserveCapacity(windowIDs.count)

        while api.iteratorAdvance(iteratorRef) {
            let wid = api.iteratorGetWindowID(iteratorRef)
            let parentID = api.iteratorGetParentID(iteratorRef)
            let attributes = api.iteratorGetAttributes(iteratorRef)
            let tags = api.iteratorGetTags(iteratorRef)
            metadataByID[wid] = SkyLightWindowMetadata(
                windowID: wid,
                parentID: parentID,
                attributes: attributes,
                tags: tags
            )
        }

        return metadataByID
    }

    private func loadSkyLightAPI() {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }

        guard
            let mainConnPtr = dlsym(handle, "SLSMainConnectionID"),
            let queryWindowsPtr = dlsym(handle, "SLSWindowQueryWindows"),
            let resultCopyPtr = dlsym(handle, "SLSWindowQueryResultCopyWindows"),
            let advancePtr = dlsym(handle, "SLSWindowIteratorAdvance"),
            let getWindowIDPtr = dlsym(handle, "SLSWindowIteratorGetWindowID"),
            let getParentIDPtr = dlsym(handle, "SLSWindowIteratorGetParentID"),
            let getAttributesPtr = dlsym(handle, "SLSWindowIteratorGetAttributes"),
            let getTagsPtr = dlsym(handle, "SLSWindowIteratorGetTags")
        else {
            dlclose(handle)
            return
        }

        let mainConnectionIDFn = unsafeBitCast(mainConnPtr, to: SLSMainConnectionIDFn.self)
        let connectionID = mainConnectionIDFn()
        guard connectionID != 0 else {
            dlclose(handle)
            return
        }

        frameworkHandle = handle
        api = API(
            connectionID: connectionID,
            queryWindows: unsafeBitCast(queryWindowsPtr, to: SLSWindowQueryWindowsFn.self),
            resultCopyWindows: unsafeBitCast(resultCopyPtr, to: SLSWindowQueryResultCopyWindowsFn.self),
            iteratorAdvance: unsafeBitCast(advancePtr, to: SLSWindowIteratorAdvanceFn.self),
            iteratorGetWindowID: unsafeBitCast(getWindowIDPtr, to: SLSWindowIteratorGetWindowIDFn.self),
            iteratorGetParentID: unsafeBitCast(getParentIDPtr, to: SLSWindowIteratorGetParentIDFn.self),
            iteratorGetAttributes: unsafeBitCast(getAttributesPtr, to: SLSWindowIteratorGetAttributesFn.self),
            iteratorGetTags: unsafeBitCast(getTagsPtr, to: SLSWindowIteratorGetTagsFn.self)
        )
    }
}

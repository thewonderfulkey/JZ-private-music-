import Foundation
import XCTest
import JZCore
@testable import JZDomain

/// 通知权限假件：记录 `status()` / `request()` 调用次数，可模拟未决定 → 授权/拒绝。
actor FakeDownloadNotificationPermission: DownloadNotificationPermissioning {
    private var current: DownloadNotificationPermission
    private let requestOutcome: DownloadNotificationPermission
    private(set) var statusCalls = 0
    private(set) var requestCalls = 0

    init(status: DownloadNotificationPermission = .notDetermined,
         requestOutcome: DownloadNotificationPermission? = nil) {
        self.current = status
        self.requestOutcome = requestOutcome ?? status
    }

    func status() async -> DownloadNotificationPermission {
        statusCalls += 1
        return current
    }

    func request() async -> DownloadNotificationPermission {
        requestCalls += 1
        if current == .notDetermined {
            current = requestOutcome
        }
        return current
    }

    func set(_ status: DownloadNotificationPermission) {
        current = status
    }
}

/// 模拟 `DownloadNotifierLive` 的唯一判定：只经 `DownloadNotificationCenter.deliveringEnabled()` 决定发不发；
/// 发不出去也只跳过、绝不抛给下载引擎。
actor CenterGatedNotifier: DownloadNotifying {
    private let center: DownloadNotificationCenter
    private(set) var delivered: [DownloadItem] = []
    private(set) var skipped = 0

    init(center: DownloadNotificationCenter) {
        self.center = center
    }

    func completed(_ item: DownloadItem) async {
        guard await center.deliveringEnabled() else {
            skipped += 1
            return
        }
        delivered.append(item)
    }
}

/// 下载完成通知开关：设置开关 + 系统权限唯一真值源（不自动请求；只在设置页打开时请求）。
@MainActor
final class DownloadNotificationCenterTests: XCTestCase {
    // MARK: - 默认关：不请求、不发通知

    func testDefaultOffDoesNotRequestPermission() async {
        let (settings, permission, diagnostics, center) = makeSUT(
            status: .notDetermined, requestOutcome: .authorized)

        let enabled = await center.isEnabled()
        XCTAssertFalse(enabled, "下载完成通知默认必须关")
        let delivering = await center.deliveringEnabled()
        XCTAssertFalse(delivering, "默认关不发通知")
        let changed = await center.reconcile()
        XCTAssertFalse(changed, "默认关时 reconcile 不改设置")

        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "默认关不得请求通知权限（首次安装/下载/完成都不弹）")
        let statusCalls = await permission.statusCalls
        XCTAssertEqual(statusCalls, 0, "默认关连系统权限状态都不必读")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.isEmpty, "默认状态不产生开关诊断：\(diagnostics.all)")
    }

    // MARK: - 只有开关打开才请求（一次）

    func testEnablingRequestsPermissionOnceAndStaysEnabledWhenAuthorized() async {
        let (settings, permission, diagnostics, center) = makeSUT(
            status: .notDetermined, requestOutcome: .authorized)

        let first = await center.setEnabled(true)
        XCTAssertEqual(first, .enabled, "未决定 → 请求一次并授权成功")
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 1, "开关打开且未决定时恰好请求一次权限")
        let enabled = await center.isEnabled()
        XCTAssertTrue(enabled, "授权后开关保持开")
        let delivering = await center.deliveringEnabled()
        XCTAssertTrue(delivering, "设置开 + 已授权 → 下载完成发通知")

        let second = await center.setEnabled(true)
        XCTAssertEqual(second, .enabled, "已授权再次打开直接成功")
        let requestsAfterSecond = await permission.requestCalls
        XCTAssertEqual(requestsAfterSecond, 1, "已授权不得重复请求权限")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertTrue(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:enabled"),
                      "开关打开成功要记诊断：\(diagnostics.all)")
    }

    // MARK: - 拒绝：开关保持关且不重复请求

    func testDeniedRemainsOffAndDoesNotRequestAgain() async {
        let (settings, permission, diagnostics, center) = makeSUT(
            status: .notDetermined, requestOutcome: .denied)

        let first = await center.setEnabled(true)
        XCTAssertEqual(first, .denied, "用户拒绝 → 开关保持关")
        let enabledAfterFirst = await center.isEnabled()
        XCTAssertFalse(enabledAfterFirst, "被拒后开关必须保持关")
        let firstRequests = await permission.requestCalls
        XCTAssertEqual(firstRequests, 1, "未决定时请求一次")
        let delivering = await center.deliveringEnabled()
        XCTAssertFalse(delivering, "被拒后即使开关残留开也不发通知")

        let second = await center.setEnabled(true)
        XCTAssertEqual(second, .denied, "已拒绝再点开仍返回 denied")
        let requestsAfterSecond = await permission.requestCalls
        XCTAssertEqual(requestsAfterSecond, 1, "已拒绝后不得再次请求系统弹窗")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:denied"),
                      "被拒要记诊断：\(diagnostics.all)")
    }

    func testSystemDeniedDoesNotRequestAgain() async {
        let (settings, permission, diagnostics, center) = makeSUT(status: .denied)

        let result = await center.setEnabled(true)
        XCTAssertEqual(result, .denied, "系统已拒绝 → 开关保持关")
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "系统已拒绝时 App 无法再弹窗，不得请求")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:denied"),
                      "系统已拒绝要记诊断：\(diagnostics.all)")
    }

    func testRequestNotGrantedKeepsOffAndDenied() async {
        // live 适配器请求失败/未通过时映射为 `.denied`；中心对任何非 authorized 结果都按拒绝收口。
        let (settings, permission, diagnostics, center) = makeSUT(
            status: .notDetermined, requestOutcome: .notDetermined)

        let result = await center.setEnabled(true)
        XCTAssertEqual(result, .denied, "请求未通过 → denied")
        let enabled = await center.isEnabled()
        XCTAssertFalse(enabled, "请求未通过后开关保持关")
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 1)
        let delivering = await center.deliveringEnabled()
        XCTAssertFalse(delivering, "请求未通过后不得发通知")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:denied"),
                      "请求未通过要记 denied 诊断：\(diagnostics.all)")
    }

    // MARK: - deliveringEnabled：开关 + 授权双条件

    func testDeliveringEnabledRequiresSwitchOnAndAuthorized() async {
        let (settings, permission, _, center) = makeSUT(status: .authorized)

        settings.set(.downloadNotifications, .bool(false))
        let offAuthorized = await center.deliveringEnabled()
        XCTAssertFalse(offAuthorized, "仅授权、开关关 → 不发")

        settings.set(.downloadNotifications, .bool(true))
        let onAuthorized = await center.deliveringEnabled()
        XCTAssertTrue(onAuthorized, "开关开 + 已授权 → 发")

        await permission.set(.denied)
        let onDenied = await center.deliveringEnabled()
        XCTAssertFalse(onDenied, "仅开关开、权限被拒 → 不发")

        await permission.set(.notDetermined)
        let onUndetermined = await center.deliveringEnabled()
        XCTAssertFalse(onUndetermined, "仅开关开、权限未决定 → 不发")

        settings.set(.downloadNotifications, .bool(false))
        await permission.set(.denied)
        let offDenied = await center.deliveringEnabled()
        XCTAssertFalse(offDenied, "开关关 + 权限被拒 → 不发")

        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "deliveringEnabled 只读，不得请求权限")
    }

    // MARK: - 关开关：只停发通知，不请求、不撤销系统授权

    func testTurningOffDoesNotRequestAndKeepsSystemAuthorization() async {
        let (settings, permission, diagnostics, center) = makeSUT(status: .authorized)

        let on = await center.setEnabled(true)
        XCTAssertEqual(on, .enabled)
        let requestsBeforeOff = await permission.requestCalls
        XCTAssertEqual(requestsBeforeOff, 0, "已授权打开开关不请求")
        let onDelivering = await center.deliveringEnabled()
        XCTAssertTrue(onDelivering)

        let off = await center.setEnabled(false)
        XCTAssertEqual(off, .disabled, "关开关返回 disabled")
        let enabled = await center.isEnabled()
        XCTAssertFalse(enabled, "关开关后设置写 false")
        let delivering = await center.deliveringEnabled()
        XCTAssertFalse(delivering, "关开关后不再发通知")
        let requestsAfterOff = await permission.requestCalls
        XCTAssertEqual(requestsAfterOff, 0, "关开关不请求权限")
        let permissionAfterOff = await permission.status()
        XCTAssertEqual(permissionAfterOff, .authorized, "关开关不撤销系统授权")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:disabled"),
                      "关开关记诊断：\(diagnostics.all)")

        // 关闭后重新打开：系统授权仍在 → 直接开，不再弹窗/请求。
        let reopened = await center.setEnabled(true)
        XCTAssertEqual(reopened, .enabled, "重新打开且已授权 → 直接开")
        let requestsAfterReopen = await permission.requestCalls
        XCTAssertEqual(requestsAfterReopen, 0, "重新打开不得再请求权限（已授权）")
        let enabledAfterReopen = await center.isEnabled()
        XCTAssertTrue(enabledAfterReopen)
        let deliveringAfterReopen = await center.deliveringEnabled()
        XCTAssertTrue(deliveringAfterReopen, "重新打开后恢复发通知")
    }

    func testTurningOffWhenNotDeterminedDoesNotRequest() async {
        let (settings, permission, diagnostics, center) = makeSUT(
            status: .notDetermined, requestOutcome: .authorized)

        let result = await center.setEnabled(false)
        XCTAssertEqual(result, .disabled, "关开关返回 disabled")
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "关开关不得请求权限（未决定也不问）")
        let statusCalls = await permission.statusCalls
        XCTAssertEqual(statusCalls, 0, "关开关连系统权限状态都不必读")
        let enabled = await center.isEnabled()
        XCTAssertFalse(enabled)
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.toggle:disabled"),
                      "关开关记诊断：\(diagnostics.all)")
    }

    // MARK: - reconcile：权限被撤时关闭开关，不请求权限

    func testReconcileClosesSwitchWhenPermissionRevoked() async {
        let (settings, permission, diagnostics, center) = makeSUT(status: .authorized)

        let on = await center.setEnabled(true)
        XCTAssertEqual(on, .enabled)
        let stillAuthorized = await center.reconcile()
        XCTAssertFalse(stillAuthorized, "权限仍授权时 reconcile 不改设置")
        let enabledWhileAuthorized = await center.isEnabled()
        XCTAssertTrue(enabledWhileAuthorized)

        await permission.set(.denied)
        let closed = await center.reconcile()
        XCTAssertTrue(closed, "系统权限被撤后 reconcile 必须关闭开关")
        let enabledAfterReconcile = await center.isEnabled()
        XCTAssertFalse(enabledAfterReconcile, "reconcile 后设置必须为关")
        let delivering = await center.deliveringEnabled()
        XCTAssertFalse(delivering)
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "reconcile 不得请求权限")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
        XCTAssertTrue(diagnostics.all.contains("notification.reconcile:disabled"),
                      "reconcile 关闭开关要记诊断：\(diagnostics.all)")

        let second = await center.reconcile()
        XCTAssertFalse(second, "开关已关，reconcile 幂等")
    }

    func testReconcileClosesStaleOnWithoutRequestingWhenNotDetermined() async {
        let (settings, permission, _, center) = makeSUT(
            status: .notDetermined, requestOutcome: .authorized)
        // 异常残留：设置为开但系统还没决定（正常路径写不出这种状态，reconcile 必须收口且不弹窗）。
        settings.set(.downloadNotifications, .bool(true))

        let closed = await center.reconcile()
        XCTAssertTrue(closed, "设置为开但系统非 authorized → reconcile 关掉开关")
        let requests = await permission.requestCalls
        XCTAssertEqual(requests, 0, "reconcile 不得发起权限请求")
        let stored = settings.bool(.downloadNotifications)
        XCTAssertFalse(stored)
    }

    // MARK: - 下载完成不因通知被拒/关闭受影响

    func testDownloadCompletesWhenNotificationDisabledOrDenied() async {
        // (a) 默认关：下载照常完成并落盘；权限不被请求；通知不发。
        do {
            let (settings, permission, _, center) = makeSUT(
                status: .notDetermined, requestOutcome: .authorized)
            let notifier = CenterGatedNotifier(center: center)
            let (engine, transport, files, store) = makeEngine(notifier: notifier)

            guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
                return XCTFail("应入队")
            }
            await finishTransfer(engine, transport, files, id: id)
            let done = await DownloadTestSupport.waitStatus(engine, id, .completed)
            XCTAssertTrue(done, "通知默认关时下载仍须完成")
            await DownloadTestSupport.wait { await notifier.skipped == 1 }
            let delivered = await notifier.delivered
            let skipped = await notifier.skipped
            XCTAssertTrue(delivered.isEmpty, "默认关不发完成通知")
            XCTAssertEqual(skipped, 1, "完成时经 deliveringEnabled 判定后跳过")
            let requests = await permission.requestCalls
            XCTAssertEqual(requests, 0, "下载完成不得请求通知权限")
            let records = await DownloadRecordStore(files: store).load()
            XCTAssertEqual(records.first?.status, .completed, "下载记录照常落盘")
            let stored = settings.bool(.downloadNotifications)
            XCTAssertFalse(stored)
        }

        // (b) 用户打开但被拒：开关保持关；下载照常完成并落盘；通知不发；只请求过那一次。
        do {
            let (settings, permission, _, center) = makeSUT(
                status: .notDetermined, requestOutcome: .denied)
            let toggle = await center.setEnabled(true)
            XCTAssertEqual(toggle, .denied)
            let notifier = CenterGatedNotifier(center: center)
            let (engine, transport, files, store) = makeEngine(notifier: notifier)

            guard case .queued(let id) = await engine.enqueue(downloadSong(), quality: .standard) else {
                return XCTFail("应入队")
            }
            await finishTransfer(engine, transport, files, id: id)
            let done = await DownloadTestSupport.waitStatus(engine, id, .completed)
            XCTAssertTrue(done, "通知权限被拒时下载仍须完成")
            await DownloadTestSupport.wait { await notifier.skipped == 1 }
            let delivered = await notifier.delivered
            let skipped = await notifier.skipped
            XCTAssertTrue(delivered.isEmpty, "权限被拒后不发完成通知")
            XCTAssertEqual(skipped, 1)
            let requests = await permission.requestCalls
            XCTAssertEqual(requests, 1, "只有用户打开开关那一次请求")
            let stored = settings.bool(.downloadNotifications)
            XCTAssertFalse(stored, "被拒后开关保持关")
            let records = await DownloadRecordStore(files: store).load()
            XCTAssertEqual(records.first?.status, .completed, "下载记录照常落盘")
        }
    }

    // MARK: - 测试装配

    private func makeSUT(status: DownloadNotificationPermission,
                         requestOutcome: DownloadNotificationPermission? = nil)
        -> (SettingsStore, FakeDownloadNotificationPermission, FakeLyricsDiagnostics,
            DownloadNotificationCenter) {
        let settings = SettingsStore(files: MemoryDownloadFileStore(),
                                     diagnostics: FakeLyricsDiagnostics())
        let permission = FakeDownloadNotificationPermission(status: status,
                                                            requestOutcome: requestOutcome)
        let diagnostics = FakeLyricsDiagnostics()
        let center = DownloadNotificationCenter(settings: settings, permission: permission,
                                                diagnostics: diagnostics)
        return (settings, permission, diagnostics, center)
    }

    private func makeEngine(notifier: any DownloadNotifying)
        -> (DownloadEngine, FakeDownloadTransport, FakeDownloadFiles, MemoryDownloadFileStore) {
        let transport = FakeDownloadTransport()
        let files = FakeDownloadFiles()
        let store = MemoryDownloadFileStore()
        let records = DownloadRecordStore(files: store, diagnostics: FakeLyricsDiagnostics())
        let engine = DownloadEngine(streams: FakeQualityStream(audio: resolvedAudio()),
                                    transport: transport, files: files, records: records,
                                    network: FakeDownloadNetwork(), settings: FakeDownloadSettings(),
                                    notifier: notifier, diagnostics: FakeLyricsDiagnostics())
        return (engine, transport, files, store)
    }

    private func finishTransfer(_ engine: DownloadEngine, _ transport: FakeDownloadTransport,
                                _ files: FakeDownloadFiles, id: DownloadID) async {
        await DownloadTestSupport.wait {
            await engine.items().first(where: { $0.id == id })?.status == .downloading
        }
        guard let path = await engine.items().first(where: { $0.id == id })?.localPath else {
            return XCTFail("下载中条目必须有目标路径")
        }
        await files.put(mp3Body(bytes: 300_000), at: path)
        await transport.emit(.completed(id, path: path, bytes: 300_000))
    }
}

import Foundation
import UIKit
import UniformTypeIdentifiers
import JZCore
import JZDomain

/// 系统文件选择器（`FilePicking` 唯一实现，M8-6 T4 / 多选文件导入）。
///
/// `UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item], asCopy: true)`：
/// 系统把选中的多个文件复制成 App 的 `Documents/Inbox` 或 tmp 副本，交给 `LocalImportSourceing.acquire` 先抢进 staging。
/// - `asCopy: true`：旧版实测这台手机会回调；`asCopy:false`/`.folder` 选择器不回调，不得回退；
/// - 多选 + 显示扩展名；顶层 VC（含 sheet 的 host）模态呈现；present 只调用一次（零等待），
///   之后由 `pickerPresentConfirmTimeout` 看门狗确认是否挂上（挂上即结束；始终没挂上才有限重试一次）；
/// - **present 前清空选择器临时副本目录**（T43）：`tmp/<bundle>-Inbox` / `Documents/Inbox` 里上一次失败/取消
///   留下的同名副本会让系统再次选择同名文件时不回调（真机 2026-12-27：遗留 98 个 → 690 首/单首都无 callback）；
/// - **不等待任何高层窗口**（T43）：下载页入口改用应用内菜单（`DownloadMoreMenu`），不再有 SwiftUI Menu 临时窗口；
///   去掉上一轮 1.5s 的退场等待 → 点击到选择器零延迟（T36 的等待是延迟根因）；
/// - 选中后等 `dismiss(animated:completion:)` 完成才回调 `.picked`（否则紧接着 present 进度页会撞上退场动画）；
/// - 取消 / 失败分开回调；每步写 `诊断/import.log`（`picker.inbox-cleanup` / `picker.presented` / `picker.callback` /
///   `picker.cancelled` / `picker.failed`）。
@MainActor
public final class DocumentPickerLive: NSObject, FilePicking, UIDocumentPickerDelegate,
                                       UIAdaptivePresentationControllerDelegate {
    private let importLog: any ImportLogging
    private var continuation: CheckedContinuation<FilePickOutcome, Never>?
    private var picker: UIDocumentPickerViewController?
    private var finished = false
    /// 选中文件后正在等系统选择器 dismissed：此时不让交互关闭回调抢先写 `.cancelled`。
    private var dismissingPick = false

    public init(importLog: any ImportLogging = NoopImportLog()) {
        self.importLog = importLog
        super.init()
    }

    public func pickAudioFiles() async -> FilePickOutcome {
        await clearPickerInbox()
        guard let host = Self.topViewController() else {
            await importLog.record("picker.failed no-presenter")
            return .failed(.unknown("import-picker-no-presenter"))
        }
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item],
                                                        asCopy: false)
        controller.allowsMultipleSelection = true
        controller.shouldShowFileExtensions = true
        controller.delegate = self
        picker = controller
        finished = false
        await importLog.record("picker.presented types=audio,item asCopy=false multiple=true")

        let outcome: FilePickOutcome = await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.present(controller, on: host, triesLeft: 3, presentRetryLeft: 1)
        }
        picker = nil
        continuation = nil
        return outcome
    }

    // MARK: - 选择器临时副本清理（T43）

    /// `asCopy:true` 的系统副本按原名落在 `tmp/<bundle>-Inbox`；残留同名文件会让下一次选择不再回调。
    /// 这些目录只属于本 App 的选择器临时副本（源文件不动），present 前清空是安全的。
    private func clearPickerInbox() async {
        let fm = FileManager.default
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory.appendingPathComponent("Documents", isDirectory: true)
        let removed = LocalLibraryPolicies.Import.clearPickerInboxes(
            temporaryURL: fm.temporaryDirectory, documentsURL: documents)
        await importLog.record("picker.inbox-cleanup removed=\(removed)")
    }

    // MARK: - 呈现

    /// 呈现确认（T43/UI #44）：present 只调用一次（零等待，不重放）；`presentingViewController` /
    /// `presentedViewController` 的建立在真机与慢模拟器上都可能晚于调用瞬间（UI #44 证明 1s 看门狗
    /// 会在慢 runner 上过早判失败；r25 证明“同步/下一主队列轮次就查”会误判并在同一轮内连发 12 次）。
    /// 因此：present 后等 `pickerPresentConfirmTimeout` 才确认是否真的挂上——挂上就不做任何事
    /// （正常路径无感知）；始终没挂上才有限重试一次，仍挂不上立即失败（不永久挂起）。
    private func present(_ controller: UIDocumentPickerViewController,
                         on host: UIViewController, triesLeft: Int, presentRetryLeft: Int) {
        guard !finished else { return }
        if let busy = host.presentedViewController {
            guard triesLeft > 0 else {
                Task { await importLog.record("picker.failed host-busy \(type(of: busy))") }
                finish(.failed(.unknown("import-picker-present-failed")))
                return
            }
            Task { await importLog.record("picker.retry host-busy \(type(of: busy)) triesLeft=\(triesLeft)") }
            DispatchQueue.main.asyncAfter(deadline: .now() + TimeBudget.pickerPresentRetryInterval.timeInterval) {
                [weak self, weak controller, weak host] in
                guard let self, let controller, let host else { return }
                self.present(controller, on: host, triesLeft: triesLeft - 1, presentRetryLeft: presentRetryLeft)
            }
            return
        }
        host.present(controller, animated: true) { [weak self, weak controller] in
            // 下滑关掉选择器时 UIKit 未必走 documentPickerWasCancelled；补一个 adaptive 回调，避免永远挂在 continuation。
            controller?.presentationController?.delegate = self
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + TimeBudget.pickerPresentConfirmTimeout.timeInterval) {
            [weak self, weak controller, weak host] in
            guard let self, let controller, !self.finished else { return }
            if controller.presentingViewController != nil { return }
            if let host, host.presentedViewController === controller { return }
            if let other = host?.presentedViewController {
                guard triesLeft > 0 else {
                    Task { await self.importLog.record("picker.failed host-busy \(type(of: other))") }
                    self.finish(.failed(.unknown("import-picker-present-failed")))
                    return
                }
                Task { await self.importLog.record("picker.retry host-busy \(type(of: other)) triesLeft=\(triesLeft)") }
                guard let nextHost = Self.topViewController() else {
                    Task { await self.importLog.record("picker.failed no-presenter") }
                    self.finish(.failed(.unknown("import-picker-no-presenter")))
                    return
                }
                self.present(controller, on: nextHost, triesLeft: triesLeft - 1, presentRetryLeft: presentRetryLeft)
                return
            }
            guard presentRetryLeft > 0 else {
                Task { await self.importLog.record("picker.failed not-presented") }
                self.finish(.failed(.unknown("import-picker-present-failed")))
                return
            }
            Task { await self.importLog.record("picker.retry not-presented") }
            guard let nextHost = Self.topViewController() else {
                Task { await self.importLog.record("picker.failed no-presenter") }
                self.finish(.failed(.unknown("import-picker-no-presenter")))
                return
            }
            self.present(controller, on: nextHost, triesLeft: triesLeft, presentRetryLeft: presentRetryLeft - 1)
        }
    }

    // MARK: - UIDocumentPickerDelegate

    public func documentPicker(_ controller: UIDocumentPickerViewController,
                               didPickDocumentsAt urls: [URL]) {
        guard !finished, !dismissingPick else { return }
        dismissingPick = true
        let picked = urls
        Task { await importLog.record("picker.callback \(urls.count)") }
        // 必须等系统选择器完全 dismissed 再 resume（T36）：下载页收到 .picked 后会立刻
        // present 导入进度/结果 sheet；若此时 picker 还在退场，SwiftUI 的 sheet 会被
        // "presentation in progress" 吞掉或延迟。不能只调 dismiss 后同步 finish。
        controller.dismiss(animated: true) { [weak self] in
            Task { @MainActor in
                self?.finish(.picked(picked))
            }
        }
    }

    public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !finished, !dismissingPick else { return }
        Task { await importLog.record("picker.cancelled") }
        finish(.cancelled)
    }

    /// 用户下滑/交互关闭选择器（程序化关闭不走这里）：按取消处理（不弹错、不导入）。
    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard !finished, !dismissingPick else { return }
        Task { await importLog.record("picker.dismissed") }
        finish(.cancelled)
    }

    private func finish(_ outcome: FilePickOutcome) {
        guard !finished else { return }
        finished = true
        dismissingPick = false
        let pending = continuation
        continuation = nil
        pending?.resume(returning: outcome)
    }

    // MARK: - 顶层 VC

    private static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private static func topViewController() -> UIViewController? {
        guard let scene = activeWindowScene() else { return nil }
        let windows = scene.windows.filter { !$0.isHidden && $0.rootViewController != nil }
        let window = windows.first(where: { $0.isKeyWindow && $0.windowLevel == .normal })
            ?? windows.first(where: \.isKeyWindow)
            ?? windows.first(where: { $0.windowLevel == .normal })
            ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

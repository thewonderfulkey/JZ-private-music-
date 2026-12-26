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
/// - 多选 + 显示扩展名；宿主只从**主窗口（normal level）**的呈现链取（SwiftUI Menu 的临时菜单 VC 不是宿主）；
///   菜单退场瞬间 UIKit 可能直接忽略 `present` 且不报错 → 以 `presentingViewController != nil` 为唯一挂上判据，
///   未挂上时在菜单退场后重试；被其它呈现占用时 0.25s 一档重试（都只做有限次数）；
/// - 选中后等 `dismiss(animated:completion:)` 完成才回调 `.picked`（否则紧接着 present 进度页会撞上退场动画）；
/// - 取消 / 失败分开回调；每步写 `诊断/import.log`（`picker.presented` / `picker.callback` / `picker.cancelled` / `picker.failed`）。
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
        guard let host = Self.topViewController() else {
            await importLog.record("picker.failed no-presenter")
            return .failed(.unknown("import-picker-no-presenter"))
        }
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item],
                                                        asCopy: true)
        controller.allowsMultipleSelection = true
        controller.shouldShowFileExtensions = true
        controller.delegate = self
        picker = controller
        finished = false
        await importLog.record("picker.presented types=audio,item asCopy=true multiple=true")

        let outcome: FilePickOutcome = await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.present(controller, on: host, busyTriesLeft: 6, presentTriesLeft: 5)
        }
        picker = nil
        continuation = nil
        return outcome
    }

    // MARK: - 呈现

    /// 呈现握手：SwiftUI Menu 的菜单退场由系统接管，`present` 在退场瞬间可能被 UIKit 忽略且不报错；
    /// 因此以 `presentingViewController != nil` 为“真的挂上了”的唯一判据：没挂上就等菜单退场后重试，
    /// 不做固定时长的盲等；宿主始终取主窗口（normal level）里的呈现链，避免把临时菜单 VC 当宿主。
    private func present(_ controller: UIDocumentPickerViewController,
                         on host: UIViewController,
                         busyTriesLeft: Int,
                         presentTriesLeft: Int) {
        guard !finished else { return }
        let currentHost: UIViewController
        if host.presentingViewController == nil && !host.isBeingDismissed {
            currentHost = host
        } else {
            currentHost = Self.topViewController() ?? host
        }
        if let busy = currentHost.presentedViewController {
            guard busyTriesLeft > 0 else {
                Task { await importLog.record("picker.failed host-busy \(type(of: busy))") }
                finish(.failed(.unknown("import-picker-present-failed")))
                return
            }
            Task { await importLog.record("picker.retry host-busy \(type(of: busy)) triesLeft=\(busyTriesLeft)") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self else { return }
                self.present(controller, on: currentHost,
                             busyTriesLeft: busyTriesLeft - 1, presentTriesLeft: presentTriesLeft)
            }
            return
        }
        currentHost.present(controller, animated: true) { [weak self, weak controller] in
            // 下滑关掉选择器时 UIKit 未必走 documentPickerWasCancelled；补一个 adaptive 回调，避免永远挂在 continuation。
            controller?.presentationController?.delegate = self
        }
        // 呈现失败（菜单退场中/极少数窗口状态）没有 delegate 回调：确认是否真的挂上；没挂上重试到菜单退场后再挂。
        Task { @MainActor [weak self, weak controller] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard let self, let controller, !self.finished else { return }
            if controller.presentingViewController == nil {
                if presentTriesLeft > 0 {
                    await self.importLog.record("picker.retry not-presented triesLeft=\(presentTriesLeft)")
                    let retryHost = Self.topViewController() ?? currentHost
                    self.present(controller, on: retryHost,
                                 busyTriesLeft: busyTriesLeft, presentTriesLeft: presentTriesLeft - 1)
                } else {
                    await self.importLog.record("picker.failed not-presented")
                    self.finish(.failed(.unknown("import-picker-present-failed")))
                }
            }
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

    /// 只从主窗口（normal level）取宿主：SwiftUI Menu 的上下文菜单窗口/临时 VC 不是宿主，
    /// 否则菜单退场会把紧接着 present 的选择器一起吞掉（CI UI #39 实测菜单入口不弹选择器）。
    private static func mainWindow(of scene: UIWindowScene) -> UIWindow? {
        let windows = scene.windows
        return windows.first { $0.isKeyWindow && $0.windowLevel == .normal && $0.rootViewController != nil }
            ?? windows.first { $0.windowLevel == .normal && $0.rootViewController != nil }
            ?? windows.first { $0.isKeyWindow && $0.rootViewController != nil }
    }

    private static func topViewController() -> UIViewController? {
        guard let scene = activeWindowScene(), let window = mainWindow(of: scene) else { return nil }
        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            if presented.isBeingDismissed { break }
            guard let view = presented.viewIfLoaded, view.window === window else { break }
            top = presented
        }
        return top
    }
}

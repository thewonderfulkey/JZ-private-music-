import Foundation
import UIKit
import UniformTypeIdentifiers
import JZCore
import JZDomain

/// 系统文件选择器（`FilePicking` 唯一实现，M8-6 T4）。
///
/// 旧版 v2.4.43 的 SwiftUI `.fileImporter` 与 v3 12-21 录屏都复现「打开按钮按下但选择器不收起/无回调」；
/// 旧版最终验证可用的是 UIKit `UIDocumentPickerViewController(forOpeningContentTypes:asCopy: true)`
/// 从顶层视图控制器模态呈现。
///
/// 2026-12-23 真机（iOS 27.2.1）实测：`asCopy: false`（就地）时「打开」按钮有按压反馈但 `didPick` 不回调——
/// 选 1 首 / 3 首 / 887 首均如此；与 M8-6 可用的唯一差异就是 asCopy，故恢复 `asCopy: true`。
/// 因此分工是：选择器只负责「库外文件」（系统把选中文件复制成 App 自有临时副本，再由导入引擎暂存/解析/落盘）；
/// 本 App 自己 Documents 里的歌（如 Download/Music 的 887 首）不走系统选择器，用 ImportSheet 的
/// 「App 内已有音乐」列表全选认领（不复制、不截断，见 `ImportEngine.performPickedImport` / `importFromAppFolder`）。
/// - `asCopy: true`：由系统把选中文件复制成 App 自有临时副本，不依赖就地 security-scope 握手；
/// - 顶层 VC（含 sheet 的 host）模态呈现；被占用时 0.3s × 3 重试；
/// - 多选 + 显示扩展名；只允许 `LocalLibraryPolicies.Import.supportedExtensions` 推导出的 UTType（不再用 `.item`）；
/// - 取消 / 失败分开回调；每步写 `诊断/import.log`（`picker.presented` / `picker.callback` / `picker.cancelled` / `picker.failed`）。
@MainActor
public final class DocumentPickerLive: NSObject, FilePicking, UIDocumentPickerDelegate,
                                       UIAdaptivePresentationControllerDelegate {
    private let importLog: any ImportLogging
    private var continuation: CheckedContinuation<FilePickOutcome, Never>?
    private var picker: UIDocumentPickerViewController?
    private var finished = false

    public init(importLog: any ImportLogging = NoopImportLog()) {
        self.importLog = importLog
        super.init()
    }

    public func pickAudioFiles() async -> FilePickOutcome {
        guard let host = Self.topViewController() else {
            await importLog.record("picker.failed no-presenter")
            return .failed(.unknown("import-picker-no-presenter"))
        }
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: Self.audioContentTypes(),
                                                        asCopy: true)
        controller.allowsMultipleSelection = true
        controller.shouldShowFileExtensions = true
        controller.delegate = self
        picker = controller
        finished = false
        await importLog.record("picker.presented types=\(Self.audioContentTypes().map(\.identifier).joined(separator: ","))")

        let outcome: FilePickOutcome = await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.present(controller, on: host, triesLeft: 3)
        }
        picker = nil
        continuation = nil
        return outcome
    }

    // MARK: - 呈现

    private func present(_ controller: UIDocumentPickerViewController,
                         on host: UIViewController, triesLeft: Int) {
        if let busy = host.presentedViewController {
            guard triesLeft > 0 else {
                Task { await importLog.record("picker.failed host-busy \(type(of: busy))") }
                finish(.failed(.unknown("import-picker-present-failed")))
                return
            }
            Task { await importLog.record("picker.retry host-busy \(type(of: busy)) triesLeft=\(triesLeft)") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self, weak controller, weak host] in
                guard let self, let controller, let host else { return }
                self.present(controller, on: host, triesLeft: triesLeft - 1)
            }
            return
        }
        host.present(controller, animated: true) { [weak self, weak controller] in
            // 下滑关掉选择器时 UIKit 未必走 documentPickerWasCancelled；补一个 adaptive 回调，避免永远挂在 continuation。
            controller?.presentationController?.delegate = self
        }
        // 呈现失败（极少数窗口状态）没有 delegate 回调：1s 后确认是否真的挂上了，避免永远挂起。
        Task { @MainActor [weak self, weak controller] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard let self, let controller, !self.finished else { return }
            if controller.presentingViewController == nil {
                await self.importLog.record("picker.failed not-presented")
                self.finish(.failed(.unknown("import-picker-present-failed")))
            }
        }
    }

    // MARK: - UIDocumentPickerDelegate

    public func documentPicker(_ controller: UIDocumentPickerViewController,
                               didPickDocumentsAt urls: [URL]) {
        guard !finished else { return }
        Task { await importLog.record("picker.callback \(urls.count)") }
        controller.dismiss(animated: true)
        finish(.picked(urls))
    }

    public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !finished else { return }
        Task { await importLog.record("picker.cancelled") }
        finish(.cancelled)
    }

    /// 用户下滑/交互关闭选择器（程序化关闭不走这里）：按取消处理（不弹错、不导入）。
    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard !finished else { return }
        Task { await importLog.record("picker.dismissed") }
        finish(.cancelled)
    }

    private func finish(_ outcome: FilePickOutcome) {
        guard !finished else { return }
        finished = true
        let pending = continuation
        continuation = nil
        pending?.resume(returning: outcome)
    }

    // MARK: - 类型 / 顶层 VC

    /// 与可播格式表同一份：mp3 / flac / m4a / aac / wav；不使用 `.item`（不让任意文件可选）。
    static func audioContentTypes() -> [UTType] {
        var types: [UTType] = []
        for ext in LocalLibraryPolicies.Import.supportedExtensions.keys.sorted() {
            if let type = utType(forExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types.isEmpty ? [.audio] : types
    }

    private static func utType(forExtension ext: String) -> UTType? {
        switch ext {
        case "mp3": return .mp3
        case "m4a": return .mpeg4Audio
        case "aac": return UTType("public.aac-audio") ?? .audio
        case "flac": return UTType("public.flac") ?? .audio
        case "wav": return .wav
        default: return UTType(filenameExtension: ext)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

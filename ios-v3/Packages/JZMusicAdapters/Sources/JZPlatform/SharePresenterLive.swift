import Foundation
import UIKit
import JZCore
import JZDomain

/// T106：系统分享 presenter（UIActivityViewController）。
/// - 卡片 PNG 写临时文件后分享，结束后删除临时 PNG；接收方看到的是图片文件。
/// - 音频文件直接分享 URL；是否删除临时音频由调用方 `ShareModel` 在 completion 里决定。
/// - 用户取消/完成都走 `completionWithItemsHandler`，保证 completion 回调与清理可靠。
/// - 顶层 VC 沿 `presentedViewController` 一路向下，兼容 fullScreenCover 播放页上再弹 sheet。
@MainActor
public final class SharePresenterLive: NSObject, SharePresenting {
    private let diagnostics: (any DiagnosticsPort)?
    private var completion: (@Sendable (Bool) -> Void)?
    private var activeController: UIActivityViewController?
    private var temporaryImageURL: URL?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        super.init()
    }

    public func present(_ request: SharePresentationRequest,
                        completion: @escaping @Sendable (Bool) -> Void) {
        guard activeController == nil else {
            completion(false)
            return
        }
        let items: [Any]
        switch request {
        case .imagePNG(let data, let suggestedFileName):
            guard let url = writeTemporaryImage(data: data, suggestedFileName: suggestedFileName) else {
                completion(false)
                return
            }
            temporaryImageURL = url
            items = [url]
        case .audioFile(let url):
            guard FileManager.default.fileExists(atPath: url.path) else {
                cleanupTemporaryImage()
                completion(false)
                return
            }
            items = [url]
        }
        guard let host = Self.topViewController() else {
            cleanupTemporaryImage()
            completion(false)
            return
        }
        self.completion = completion
        let controller = UIActivityViewController(activityItems: items,
                                                  applicationActivities: nil)
        activeController = controller
        controller.completionWithItemsHandler = { [weak self] _, completed, _, _ in
            Task { @MainActor in
                self?.finishPresentation(completed: completed)
            }
        }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(x: host.view.bounds.midX,
                                        y: host.view.bounds.midY,
                                        width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        host.present(controller, animated: true)
    }

    private func finishPresentation(completed: Bool) {
        let callback = completion
        completion = nil
        activeController = nil
        cleanupTemporaryImage()
        callback?(completed)
    }

    private func writeTemporaryImage(data: Data, suggestedFileName: String) -> URL? {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(SharePolicies.cardImageDirectoryName, isDirectory: true)
        let rawName = (suggestedFileName as NSString).lastPathComponent
        let safeName = rawName.isEmpty ? SharePolicies.cardFileName : rawName
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(UUID().uuidString + "-" + safeName)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            diagnostics?.record("share.temp-png-write-failed", level: .error)
            return nil
        }
    }

    private func cleanupTemporaryImage() {
        guard let url = temporaryImageURL else { return }
        temporaryImageURL = nil
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            diagnostics?.record("share.temp-png-remove-failed", level: .warning)
        }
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

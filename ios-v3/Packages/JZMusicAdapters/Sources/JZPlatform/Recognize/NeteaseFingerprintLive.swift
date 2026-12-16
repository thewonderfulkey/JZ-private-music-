import Foundation
import JZCore
import JZDomain
#if canImport(WebKit)
import WebKit
#if canImport(UIKit)
import UIKit
#endif
#endif

#if canImport(WebKit)

/// 网易指纹桥（JZPlatform）：隐藏 `WKWebView` 载入 `recognizer.html`（连同同目录的
/// `afp_wasm_b64.js` / `sandbox.bundle.js` 两个资产），把页面里 `window.AndroidBridge.onResult`
/// 的 `{kind, payload}` 通过 `bridge` 消息处理器转回原生；`encode` 走 `window.__encode('base64')`。
///
/// 线程安全：类型整体 `@MainActor`（WebView、状态机、回调都只在主线程）；对外 `encode` 是
/// `nonisolated` async 入口，只通过 `await` 跳主线程，不直接触碰状态。不是单例（G05）：
/// 由 `AppContainer` 构造一次并向下注入。
///
/// 惰性 + 挂载：`init` 只存 diagnostics，不读资源、不建 WebView；首次 `encode` 才建 1×1 隐藏
/// `WKWebView`（透明、不交互）并挂到活动窗口的视图树（旧版经 `UIViewRepresentable` 挂在界面里；
/// 未挂载的 WebView 在 iOS 上可能被节流/挂起，ready 轮询与 wasm 编译不跑或很慢）。`deinit` 在主线程摘除。
///
/// 失败口径（D-16：只降级网易通道，不崩、不阻塞酷狗）：
/// - `recognizer.html` 不在包里 → `.unknown("recognize-fingerprint-missing")`（诊断 `recognize.fingerprint:missing`）；
/// - 引擎脚本加载失败（`ready:0`）/ JS 回 `error` / 编码结果为空 → `.unknown("recognize-fingerprint-failed")`；
/// - 等待就绪或等待编码超过 `deadline` 或 `RecognizePolicies` 超时 → `.unknown("recognize-fingerprint-timeout")`。
@MainActor
public final class NeteaseFingerprintLive: RecognizeFingerprintEncoding, @unchecked Sendable {
    private enum LoadState: Equatable {
        case idle
        case loading
        case ready
        case failed(String)
    }

    private struct EncodeReply {
        let ok: Bool
        let payload: String
    }

    private let diagnostics: (any DiagnosticsPort)?
    private var state: LoadState = .idle
    private var webView: WKWebView?
    private var bridge: Bridge?
    private var readyWaiters: [CheckedContinuation<Bool, Never>] = []
    private var encodeWaiter: CheckedContinuation<EncodeReply?, Never>?
    /// 桥回包不带请求号：同时只允许一次编码在飞（引擎串行调用；并发第二路快速失败，避免互相抢 waiter）。
    private var encoding = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    deinit {
        // AppContainer 持有到进程结束；兜底把 1×1 WebView 从窗口摘掉。deinit 不保证在主线程，
        // 只在主线程用 assumeIsolated 触碰视图；否则跳过（对象销毁时由持有链自然释放，不阻塞）。
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                webView?.removeFromSuperview()
            }
        }
    }

    // MARK: - RecognizeFingerprintEncoding

    nonisolated public func encode(pcm16: Data, before deadline: Deadline) async -> Result<String, AppFailure> {
        await encodeOnMain(pcm16: pcm16, before: deadline)
    }

    // MARK: - 主线程流程

    private func encodeOnMain(pcm16: Data, before deadline: Deadline) async -> Result<String, AppFailure> {
        guard !encoding else {
            diagnostics?.record("recognize.fingerprint:busy", level: .warning)
            return .failure(.unknown("recognize-fingerprint-failed"))
        }
        encoding = true
        defer { encoding = false }
        let effective = Deadline.after(RecognizePolicies.fingerprintEncodeTimeout).capped(by: deadline)
        guard effective.remaining > .zero else { return timeoutFailure() }

        if let failure = await ensureReady(before: effective) {
            return .failure(failure)
        }
        guard let base64 = FingerprintPCM.float32Base64(pcm16: pcm16) else {
            diagnostics?.record("recognize.fingerprint:encode-failed", level: .warning)
            return .failure(.unknown("recognize-fingerprint-failed"))
        }
        return await evaluateAndWait(base64: base64, before: effective)
    }

    /// 确保 WKWebView 已载入且页面引擎就绪；成功返回 nil，失败返回对应 `AppFailure`。
    private func ensureReady(before deadline: Deadline) async -> AppFailure? {
        switch ensureEngineLoaded() {
        case .ready:
            return nil
        case .failed(let reason):
            return failureValue(forState: reason)
        case .idle, .loading:
            let readyDeadline = Deadline.after(RecognizePolicies.fingerprintReadyTimeout).capped(by: deadline)
            guard readyDeadline.remaining > .zero else {
                diagnostics?.record("recognize.fingerprint:timeout", level: .warning)
                return .unknown("recognize-fingerprint-timeout")
            }
            let ready = await waitReady(before: readyDeadline)
            if ready { return nil }
            if case .failed(let reason) = state { return failureValue(forState: reason) }
            if state == .ready { return nil }
            diagnostics?.record("recognize.fingerprint:timeout", level: .warning)
            return .unknown("recognize-fingerprint-timeout")
        }
    }

    private func ensureEngineLoaded() -> LoadState {
        switch state {
        case .ready, .failed:
            return state
        case .idle:
            loadEngine()
            return state
        case .loading:
            return state
        }
    }

    private func loadEngine() {
        if webView != nil { return }
        guard let url = Bundle.main.url(forResource: "recognizer", withExtension: "html") else {
            state = .failed("missing")
            diagnostics?.record("recognize.fingerprint:missing", level: .error)
            return
        }
        let controller = WKUserContentController()
        let bridge = Bridge()
        bridge.owner = self
        controller.add(bridge, name: "bridge")
        controller.addUserScript(WKUserScript(source: Self.bridgeShim,
                                              injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        #if canImport(UIKit)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.isUserInteractionEnabled = false
        web.alpha = 0.01
        web.isHidden = false
        attachToActiveWindow(web)
        #endif
        webView = web
        self.bridge = bridge
        state = .loading
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    #if canImport(UIKit)
    /// 把 1×1 隐藏 WebView 挂到活动窗口的视图树（首次 `encode` 才做；`init` 仍不碰 WebKit/资源）。
    ///
    /// 旧版经 `UIViewRepresentable` 把 WebView 挂在界面里；iOS 上未挂载的 `WKWebView` 可能被 WebKit
    /// 节流/挂起，页面的 `setInterval` ready 轮询与 wasm 编译可能不跑或很慢。找不到活动窗口/窗口时
    /// 跳过挂载（不崩、不改逻辑，后续仍按超时/D-16 降级处理）。
    private func attachToActiveWindow(_ web: WKWebView) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let scene, let window = scene.keyWindow ?? scene.windows.first else { return }
        web.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        window.addSubview(web)
    }
    #endif

    /// 等页面引擎就绪：`ready` 消息一到即恢复；超时恢复 false（状态留在 loading，下次还能再等）。
    private func waitReady(before deadline: Deadline) async -> Bool {
        switch state {
        case .ready: return true
        case .failed: return false
        case .idle, .loading: break
        }
        let remaining = deadline.remaining
        guard remaining > .zero else { return false }
        let timeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(for: remaining)
            } catch {
                return
            }
            self?.timeoutReady()
        }
        let ready = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            if state == .ready {
                continuation.resume(returning: true)
            } else if case .failed = state {
                continuation.resume(returning: false)
            } else {
                readyWaiters.append(continuation)
            }
        }
        timeoutTask.cancel()
        return ready
    }

    /// 先挂 waiter 再执行 JS：桥回包可能早于 `evaluateJavaScript` 返回；超时/异常都会恢复 waiter。
    private func evaluateAndWait(base64: String, before deadline: Deadline) async -> Result<String, AppFailure> {
        guard let webView else {
            diagnostics?.record("recognize.fingerprint:missing", level: .error)
            return .failure(.unknown("recognize-fingerprint-missing"))
        }
        let remaining = deadline.remaining
        guard remaining > .zero else { return timeoutFailure() }
        let js = "window.__encode('\(base64)')"
        let timeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(for: remaining)
            } catch {
                return
            }
            self?.timeoutEncode()
        }
        let reply = await withCheckedContinuation { (continuation: CheckedContinuation<EncodeReply?, Never>) in
            encodeWaiter = continuation
            Task { @MainActor [weak self] in
                do {
                    _ = try await webView.evaluateJavaScript(js)
                } catch {
                    self?.handleEvaluateFailure()
                }
            }
        }
        timeoutTask.cancel()
        guard let reply else { return timeoutFailure() }
        guard reply.ok, !reply.payload.isEmpty else {
            diagnostics?.record("recognize.fingerprint:encode-failed", level: .warning)
            return .failure(.unknown("recognize-fingerprint-failed"))
        }
        diagnostics?.record("recognize.fingerprint:ok", level: .info)
        return .success(reply.payload)
    }

    // MARK: - JS 桥回调（均在主线程）

    private func handleBridge(kind: String, payload: String) {
        switch kind {
        case "ready":
            if payload == "1" {
                state = .ready
                finishReadyWaiters(true)
            } else {
                state = .failed("engine")
                diagnostics?.record("recognize.fingerprint:engine-failed", level: .error)
                finishReadyWaiters(false)
            }
        case "ok":
            resumeEncode(EncodeReply(ok: true, payload: payload))
        case "error":
            resumeEncode(EncodeReply(ok: false, payload: payload))
        default:
            break
        }
    }

    private func finishReadyWaiters(_ ready: Bool) {
        let waiters = readyWaiters
        readyWaiters = []
        for waiter in waiters { waiter.resume(returning: ready) }
    }

    private func timeoutReady() {
        guard state != .ready else { return }
        if case .failed = state { return }
        finishReadyWaiters(false)
    }

    private func timeoutEncode() {
        resumeEncode(nil)
    }

    private func handleEvaluateFailure() {
        guard encodeWaiter != nil else { return }
        diagnostics?.record("recognize.fingerprint:encode-failed", level: .warning)
        resumeEncode(EncodeReply(ok: false, payload: "evaluate-failed"))
    }

    private func resumeEncode(_ reply: EncodeReply?) {
        guard let waiter = encodeWaiter else { return }
        encodeWaiter = nil
        waiter.resume(returning: reply)
    }

    // MARK: - 失败映射

    private func timeoutFailure() -> Result<String, AppFailure> {
        diagnostics?.record("recognize.fingerprint:timeout", level: .warning)
        return .failure(.unknown("recognize-fingerprint-timeout"))
    }

    private func failureValue(forState reason: String) -> AppFailure {
        reason == "missing"
            ? .unknown("recognize-fingerprint-missing")
            : .unknown("recognize-fingerprint-failed")
    }

    // MARK: - 页面 shim / 桥

    /// Android 侧约定的桥：页面 `post(kind, payload)` → `window.AndroidBridge.onResult` → `bridge` 消息。
    private static let bridgeShim = """
    window.AndroidBridge = {
      onResult: function (kind, payload) {
        try {
          window.webkit.messageHandlers.bridge.postMessage({
            kind: String(kind),
            payload: String(payload)
          });
        } catch (e) { /* 页面销毁后回调失败，忽略 */ }
      }
    };
    """

    private final class Bridge: NSObject, WKScriptMessageHandler {
        weak var owner: NeteaseFingerprintLive?

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let kind = body["kind"] as? String,
                  let payload = body["payload"] as? String else { return }
            Task { @MainActor [weak owner] in
                owner?.handleBridge(kind: kind, payload: payload)
            }
        }
    }
}

#else

/// 无 WebKit 平台（Linux 编译用）的占位：指纹不可用 → 明确 failure（D-16 降级，不崩）。
public final class NeteaseFingerprintLive: RecognizeFingerprintEncoding, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func encode(pcm16: Data, before deadline: Deadline) async -> Result<String, AppFailure> {
        diagnostics?.record("recognize.fingerprint:missing", level: .warning)
        return .failure(.unknown("recognize-fingerprint-missing"))
    }
}

#endif

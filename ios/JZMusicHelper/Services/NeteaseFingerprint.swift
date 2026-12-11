import Foundation
import WebKit














@MainActor
final class NeteaseFingerprint {

    static let shared = NeteaseFingerprint()

    enum State: Equatable {
        case idle
        case loading
        case ready
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var lastError = ""

    private var webView: WKWebView?
    private var encodeResult: (ok: Bool, payload: String)?

    private init() {}




    func hostWebView() -> WKWebView {
        if let webView { return webView }

        let controller = WKUserContentController()
        let bridge = Bridge()
        bridge.owner = self
        controller.add(bridge, name: "bridge")
        controller.addUserScript(WKUserScript(source: Self.shim, injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.allowsInlineMediaPlayback = true

        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.isUserInteractionEnabled = false
        webView = web
        load()
        return web
    }

    private func load() {
        guard let url = Bundle.main.url(forResource: "recognizer", withExtension: "html") else {
            state = .failed("指纹页面没打进包（recognizer.html 缺失）")
            return
        }
        state = .loading
        webView?.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }



    func waitReady(timeout: TimeInterval = 6) async -> Bool {  // timeout-dup-ok 等 wasm 引擎编译完，不是网络超时
        _ = hostWebView()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            switch state {
            case .ready: return true
            case .failed: return false
            default: break
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        return state == .ready
    }

    var isReady: Bool { state == .ready }




    func encode(pcm16: Data) async -> String? {
        guard await waitReady() else { return nil }
        guard let base64 = FingerprintPCM.float32Base64(pcm16: pcm16) else { return nil }

        encodeResult = nil
        let js = "window.__encode('\(base64)')"
        _ = try? await webView?.evaluateJavaScript(js)

        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if let result = encodeResult {
                encodeResult = nil
                guard result.ok, !result.payload.isEmpty else {
                    lastError = result.payload
                    return nil
                }
                return result.payload
            }
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        lastError = "指纹引擎超时"
        return nil
    }




    private static let shim = """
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

    fileprivate func handle(kind: String, payload: String) {
        switch kind {
        case "ready":
            state = payload == "1" ? .ready : .failed("指纹引擎加载失败")
        case "ok":
            encodeResult = (true, payload)
        case "error":
            lastError = payload
            encodeResult = (false, payload)
        default:
            break
        }
    }


    private final class Bridge: NSObject, WKScriptMessageHandler {
        weak var owner: NeteaseFingerprint?

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let kind = body["kind"] as? String,
                  let payload = body["payload"] as? String else { return }
            Task { @MainActor [weak owner] in
                owner?.handle(kind: kind, payload: payload)
            }
        }
    }
}

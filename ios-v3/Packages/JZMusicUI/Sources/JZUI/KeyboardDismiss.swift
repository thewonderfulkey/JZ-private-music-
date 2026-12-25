import SwiftUI
import UIKit // gate-g02-ok M8-10 T5：全局“点键盘外收键盘”必须在窗口层挂手势，JZUI 组件统一封装

/// 全局“点键盘外自动收键盘”安装器（M8-10 T5）。
///
/// - 只在窗口挂一个 `UITapGestureRecognizer`（`cancelsTouchesInView = false`，不吞按钮/滚动）；
/// - 手指落在输入框（UITextField/UITextView/UISearchBar）内不处理，保留连续输入/切换焦点；
/// - 手指落在键盘上属于键盘窗口，不会触发本手势；
/// - 其余任意点击先 resignFirstResponder，让这次点击原有的行/按钮动作照常执行。
public struct JZKeyboardDismissTapInstaller: UIViewRepresentable {
    public init() {}

    public func makeUIView(context: Context) -> InstallerView {
        InstallerView()
    }

    public func updateUIView(_ uiView: InstallerView, context: Context) {}

    public final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?
        private var tapRecognizer: UITapGestureRecognizer?

        public override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window {
                install(on: window)
            } else {
                uninstall()
            }
        }

        private func install(on window: UIWindow) {
            guard installedWindow !== window || tapRecognizer == nil else { return }
            uninstall()
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            installedWindow = window
            tapRecognizer = tap
        }

        private func uninstall() {
            if let tapRecognizer, let installedWindow {
                installedWindow.removeGestureRecognizer(tapRecognizer)
            }
            tapRecognizer = nil
            installedWindow = nil
        }

        @objc private func handleTap() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                            to: nil, from: nil, for: nil)
        }

        public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                      shouldReceive touch: UITouch) -> Bool {
            var view: UIView? = touch.view
            while let current = view {
                if current is UITextField || current is UITextView || current is UISearchBar {
                    return false
                }
                view = current.superview
            }
            return true
        }

        /// 与 SwiftUI 按钮/滚动手势同时识别：点按钮时既收键盘，也照常执行按钮动作。
        public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                      shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

public extension View {
    /// 挂在 App 根视图：点键盘外任何位置自动收起键盘，不拦截原点击动作。
    func jzKeyboardDismissOnTapOutside() -> some View {
        background(JZKeyboardDismissTapInstaller())
    }
}

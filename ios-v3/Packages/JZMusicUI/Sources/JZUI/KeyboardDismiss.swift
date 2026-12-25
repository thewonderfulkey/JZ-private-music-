import SwiftUI
import UIKit // gate-g02-ok M8-11 T7：全局“键盘外任意触摸收键盘”必须在窗口层挂手势，JZUI 组件统一封装

/// 键盘外任意触摸（点按/滑动/长按）即收键盘（M8-10 T5；M8-11 扩到非点按触摸）。
///
/// - 只在窗口挂一个被动 `UIGestureRecognizer`（`cancelsTouchesInView = false`，不吞按钮/滚动）；
/// - 手指落在输入框（UITextField/UITextView/UISearchBar/UITextInput）内不处理，保留连续输入/改光标；
/// - 手指落在键盘窗口不经过本窗口手势，不会误收键盘；
/// - 其余任意触摸在 **touch-down** 即 resignFirstResponder，让这次点击/滚动原有动作照常执行；
/// - 与按钮/滚动/导航手势同时识别（不抢占、不要求失败）。
public struct JZKeyboardDismissTapInstaller: UIViewRepresentable {
    public init() {}

    public func makeUIView(context: Context) -> InstallerView {
        InstallerView()
    }

    public func updateUIView(_ uiView: InstallerView, context: Context) {}

    public final class InstallerView: UIView {
        private weak var installedWindow: UIWindow?
        private var dismissRecognizer: JZTouchOutsideDismissRecognizer?

        public override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window {
                install(on: window)
            } else {
                uninstall()
            }
        }

        private func install(on window: UIWindow) {
            guard installedWindow !== window || dismissRecognizer == nil else { return }
            uninstall()
            let recognizer = JZTouchOutsideDismissRecognizer(target: nil, action: nil)
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            window.addGestureRecognizer(recognizer)
            installedWindow = window
            dismissRecognizer = recognizer
        }

        private func uninstall() {
            if let dismissRecognizer, let installedWindow {
                installedWindow.removeGestureRecognizer(dismissRecognizer)
            }
            dismissRecognizer = nil
            installedWindow = nil
        }
    }
}

/// 被动监听窗口内的触摸起点：不改变手势状态（保持 possible），只负责收起键盘；
/// `cancelsTouchesInView = false` 保证按钮/滚动/滑动手势继续收到完整触摸。
final class JZTouchOutsideDismissRecognizer: UIGestureRecognizer {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        if Self.isInsideTextInput(touch.view) { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }

    private static func isInsideTextInput(_ view: UIView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate is UITextField
                || candidate is UITextView
                || candidate is UISearchBar
                || candidate is any UITextInput {
                return true
            }
            current = candidate.superview
        }
        return false
    }
}

public extension View {
    /// 挂在 App 根视图：键盘显示时，键盘外任意触摸（含滑动）自动收起键盘，不拦截原点击/滚动手势。
    func jzKeyboardDismissOnTapOutside() -> some View {
        background(JZKeyboardDismissTapInstaller())
    }
}

import SwiftUI
import UIKit // gate-g02-ok 仅用于读取 UIKit 页面转场结束时机（JZUI 组件封装；不碰网络/文件/业务）

/// 页面 push / sheet 呈现转场结束时回调一次（UIKit `transitionCoordinator`）。
/// 给「转场结束后再聚焦键盘 / 滚动定位」用，避免焦点/键盘抢跑拖慢转场。
public struct JZTransitionCompletionView: UIViewControllerRepresentable {
    private let onCompleted: () -> Void

    public init(onCompleted: @escaping () -> Void) {
        self.onCompleted = onCompleted
    }

    public func makeUIViewController(context: Context) -> Controller {
        Controller(onCompleted: onCompleted)
    }

    public func updateUIViewController(_ uiViewController: Controller, context: Context) {
        uiViewController.onCompleted = onCompleted
    }

    public final class Controller: UIViewController {
        var onCompleted: () -> Void
        private var notified = false

        init(onCompleted: @escaping () -> Void) {
            self.onCompleted = onCompleted
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        public override func loadView() {
            let root = UIView()
            root.backgroundColor = .clear
            root.isUserInteractionEnabled = false
            view = root
        }

        public override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !notified else { return }
            if let coordinator = transitionCoordinator {
                coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                    DispatchQueue.main.async { self?.notifyIfNeeded() }
                }
            } else {
                notifyIfNeeded()
            }
        }

        private func notifyIfNeeded() {
            guard !notified else { return }
            notified = true
            onCompleted()
        }
    }
}

public extension View {
    /// 当前页面转场结束后执行一次（不占布局；无转场时立即回调）。
    func jzOnTransitionCompleted(_ action: @escaping () -> Void) -> some View {
        background(JZTransitionCompletionView(onCompleted: action))
    }
}

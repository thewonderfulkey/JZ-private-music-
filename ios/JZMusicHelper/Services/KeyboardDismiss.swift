import SwiftUI
import UIKit















enum KeyboardDismiss {


    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }


    static func install() {
        guard !installed else { return }
        installed = true
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main
        ) { _ in
            DispatchQueue.main.async { configureScrollViews() }
        }

        NotificationCenter.default.addObserver(
            forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main
        ) { _ in
            DispatchQueue.main.async { configureScrollViews() }
        }
        configureScrollViews()
    }

    private static var installed = false


    static func configureScrollViews() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                setKeyboardDismissMode(in: window)
            }
        }
    }

    private static func setKeyboardDismissMode(in view: UIView) {
        if let scroll = view as? UIScrollView, scroll.keyboardDismissMode != .onDrag {
            scroll.keyboardDismissMode = .onDrag
        }
        for child in view.subviews {
            setKeyboardDismissMode(in: child)
        }
    }
}



private struct DismissKeyboardOnTap: ViewModifier {
    func body(content: Content) -> some View {
        content

            .simultaneousGesture(TapGesture().onEnded { KeyboardDismiss.dismiss() })
    }
}

extension View {

    func dismissKeyboardOnTap() -> some View {
        modifier(DismissKeyboardOnTap())
    }
}

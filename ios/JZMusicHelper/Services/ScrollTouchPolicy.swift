import UIKit

@MainActor
enum ScrollTouchPolicy {

    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        let cls: AnyClass = UIScrollView.self
        let selector = #selector(UIView.didMoveToWindow)
        guard let inherited = class_getInstanceMethod(UIView.self, selector),
              let hook = class_getInstanceMethod(
                cls, #selector(UIScrollView.jz_applyScrollTouchPolicy))
        else { return }
        class_addMethod(cls, selector,
                        method_getImplementation(inherited),
                        method_getTypeEncoding(inherited))
        guard let own = class_getInstanceMethod(cls, selector) else { return }
        method_exchangeImplementations(own, hook)
    }
}

extension UIScrollView {

    @objc fileprivate func jz_applyScrollTouchPolicy() {
        jz_applyScrollTouchPolicy()
        if delaysContentTouches { delaysContentTouches = false }
    }
}

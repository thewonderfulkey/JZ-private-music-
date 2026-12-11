import SwiftUI
import UIKit















enum KeyboardDismiss {


    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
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

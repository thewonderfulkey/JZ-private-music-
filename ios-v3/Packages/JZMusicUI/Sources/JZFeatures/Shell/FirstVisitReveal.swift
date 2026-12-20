import SwiftUI
import JZCore

/// 首访淡入（旧版 `RootTabView.FirstVisitReveal`，U21）：首次进入某 Tab 时整页 opacity 0→1，
/// `easeOut(MotionPolicies.firstVisitFade)`（0.22s）；Reduce Motion 直接显示。
/// 保活后视图只建一次，所以只在第一次 `onAppear` 播一次；已访问 Tab 再切回由外壳的交叉淡变负责，不重播首访。
struct FirstVisitReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .onAppear {
                if reduceMotion {
                    revealed = true
                } else {
                    withAnimation(.easeOut(duration: MotionPolicies.firstVisitFade)) {
                        revealed = true
                    }
                }
            }
    }
}

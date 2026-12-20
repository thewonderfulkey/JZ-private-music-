import SwiftUI
import JZCore

/// 行点击「全局只留最后一次」调度（旧版 `AppRouter.RowTap.pending` 同款）：
/// 0.30s 延迟窗口内先点 A 再点 B，A 的待执行动作被取消，只执行 B（跨行也取消，不只是同一行）。
/// `JZRowButton` 与下载行状态条/勾选圈等「同一行的其它命中区」共用，保证整行行为一致。
@MainActor
public enum JZRowActionGate {
    private static var pending: Task<Void, Never>?

    /// - `delayed`: 点歌/开页类走 0.30s 延迟 + 全局取消；编辑/重试/重下等传 false（立即执行，不参与延迟队列）。
    public static func perform(delayed: Bool, action: @escaping () -> Void) {
        guard delayed else {
            action()
            return
        }
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(PressTiming.rowActionDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            action()
        }
    }
}

/// 列表行统一点击反馈（旧版 TapFlashBand + RowTap 0.30s）：
/// - 点行松手后：主文字色 18% 的亮带从 52% 宽铺到 100%（0.16s），停一拍后 0.17s 淡出；
/// - 真正动作（起播/开页）延后 0.30s，让高亮先被看见；**跨行连点也只执行最后一次**（`JZRowActionGate`）；
/// - Reduce Motion：不铺宽，直接整行淡入淡出；
/// - 无障碍：标识符/朗读标签挂在真正的 Button 上（XCUITest 仍按 `app.buttons[...]` 找到）。
@MainActor
public struct JZRowButton<Label: View>: View {
    private let identifier: String?
    private let labelText: String?
    private let delaysAction: Bool
    private let action: () -> Void
    private let label: Label

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flashProgress: CGFloat = 0
    @State private var flashAlpha: Double = 0
    @State private var fadeTask: Task<Void, Never>?

    /// - `delaysAction`: 旧版 `RowTap` 的 0.30s 延迟只用于「点歌/开页」（亮带先被看见）；
    ///   编辑态选中、失败重试等非播放/开页动作传 `false`（避免选中/菜单慢半拍，旧版也不延迟）。
    public init(identifier: String? = nil,
                accessibilityLabel: String? = nil,
                delaysAction: Bool = true,
                action: @escaping () -> Void,
                @ViewBuilder label: () -> Label) {
        self.identifier = identifier
        self.labelText = accessibilityLabel
        self.delaysAction = delaysAction
        self.action = action
        self.label = label()
    }

    public var body: some View {
        decoratedButton
    }

    @ViewBuilder
    private var decoratedButton: some View {
        if let identifier, let labelText {
            button
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(labelText)
        } else if let identifier {
            button.accessibilityIdentifier(identifier)
        } else if let labelText {
            button.accessibilityLabel(labelText)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: handleTap) {
            label
                .background(alignment: .center) { flashBand }
        }
        .buttonStyle(.plain)
    }

    private var flashBand: some View {
        Rectangle()
            .fill(Palette.primaryText)
            .scaleEffect(x: max(flashProgress, 0.001), y: 1, anchor: .center)
            .opacity(flashAlpha)
            .allowsHitTesting(false)
    }

    private func handleTap() {
        fadeTask?.cancel()

        if reduceMotion {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                flashProgress = 1
                flashAlpha = PressTiming.washAlphaTap
            }
            fadeTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 190_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: PressTiming.tapFade)) { flashAlpha = 0 }
            }
        } else {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                flashProgress = PressTiming.washStartWidth
                flashAlpha = PressTiming.washAlphaIn
            }
            withAnimation(.easeInOut(duration: PressTiming.washExpand)) {
                flashProgress = 1
            }
            withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                flashAlpha = PressTiming.washAlphaTap
            }
            fadeTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(PressTiming.washSettled * 1_000_000_000))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: PressTiming.tapFade)) { flashAlpha = 0 }
            }
        }

        JZRowActionGate.perform(delayed: delaysAction, action: action)
    }
}

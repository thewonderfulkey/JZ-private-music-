import SwiftUI
import JZCore

/// 行点击「全局只留最后一次」调度（旧版 `AppRouter.RowTap.pending` 同款）：
/// 0.30s 延迟窗口内先点 A 再点 B，A 的待执行动作被取消，只执行 B（跨行也取消，不只是同一行）。
/// `JZRowShell` / `JZRowButton` 与下载行状态条/勾选圈等「同一行的其它命中区」共用，保证整行行为一致。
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

/// 列表行统一点击反馈壳（旧版 TapFlashBand + RowTap 0.30s；M8-6 T1 统一行引擎）：
/// - 行 `content` 自己铺满整行（含尾部 accessory 预留槽），亮带是整行 Button label 的背景 → 覆盖整行宽×行高；
/// - `accessory` 叠在行 Button 上层（如心形 44×44）：点 accessory 只走它自己的动作，**不触发**行 Button/亮带；
///   点其余整行区域走行 Button → 亮带铺满整行（含心形下方）；
/// - 不在 Button 里再嵌 Button（避免嵌套命中不确定）；accessory 与行 Button 是 ZStack 兄弟层；
/// - 点行松手后：主文字色 18% 的亮带从 52% 宽铺到 100%（0.16s），停一拍（0.20s）后 0.17s 淡出；
/// - 真正动作（起播/开页）延后 0.30s，让高亮先被看见；跨行连点也只执行最后一次；
/// - Reduce Motion：不铺宽，直接整行淡入淡出；
/// - 无障碍：标识符/朗读标签挂在真正的行 Button 上；accessory（心形/徽标）保留自己的标识与朗读。
@MainActor
public struct JZRowShell<Content: View, Accessory: View>: View {
    private let identifier: String?
    private let labelText: String?
    /// 可选无障碍 value（如选中列表行「当前」）；默认不设，保持既有行的朗读不变。
    private let accessibilityValue: String?
    private let isSelected: Bool
    private let delaysAction: Bool
    private let action: () -> Void
    private let content: Content
    private let accessory: Accessory
    /// 可选尾注（如下载行「下载完成」状态条）：不进主 Button 的无障碍/朗读标签，但仍在同一亮带容器里；
    /// 点尾注与点主行共用同一 `handleTap`（亮带铺满主行+尾注）；红下按钮等独立命中由调用方在
    /// `footerTriggersAction: false` 时自行处理。
    private let footer: AnyView?
    private let footerTriggersAction: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flashProgress: CGFloat = 0
    @State private var flashAlpha: Double = 0
    @State private var fadeTask: Task<Void, Never>?

    /// - `delaysAction`: 旧版 `RowTap` 的 0.30s 延迟只用于「点歌/开页」（亮带先被看见）；
    ///   编辑态选中、失败重试、队列跳转等非播放/开页动作传 `false`（避免选中/菜单慢半拍，旧版也不延迟）。
    /// - `footer`: 可选尾注（不并入按钮朗读）；`footerTriggersAction` 为 true 时点尾注也触发行动作与整行亮带。
    public init(identifier: String? = nil,
                accessibilityLabel: String? = nil,
                accessibilityValue: String? = nil,
                isSelected: Bool = false,
                delaysAction: Bool = true,
                footer: AnyView? = nil,
                footerTriggersAction: Bool = true,
                action: @escaping () -> Void,
                @ViewBuilder content: () -> Content,
                @ViewBuilder accessory: () -> Accessory) {
        self.identifier = identifier
        self.labelText = accessibilityLabel
        self.accessibilityValue = accessibilityValue
        self.isSelected = isSelected
        self.delaysAction = delaysAction
        self.footer = footer
        self.footerTriggersAction = footerTriggersAction
        self.action = action
        self.content = content()
        self.accessory = accessory()
    }

    public var body: some View {
        ZStack(alignment: .trailing) {
            VStack(alignment: .leading, spacing: 0) {
                decoratedButton
                if let footer {
                    footer
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if footerTriggersAction { handleTap() }
                        }
                }
            }
            // 亮带罩住整行（主内容 + 尾注）；无尾注行等价于只罩主内容。
            .background(alignment: .center) { flashBand }
            accessory
        }
    }

    @ViewBuilder
    private var decoratedButton: some View {
        if let identifier, let labelText {
            button
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(labelText)
                .modifier(JZRowAccessibilityModifier(value: accessibilityValue, selected: isSelected))
        } else if let identifier {
            button
                .accessibilityIdentifier(identifier)
                .modifier(JZRowAccessibilityModifier(value: accessibilityValue, selected: isSelected))
        } else if let labelText {
            button
                .accessibilityLabel(labelText)
                .modifier(JZRowAccessibilityModifier(value: accessibilityValue, selected: isSelected))
        } else {
            button
                .modifier(JZRowAccessibilityModifier(value: accessibilityValue, selected: isSelected))
        }
    }

    private var button: some View {
        Button(action: handleTap) {
            content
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

public extension JZRowShell where Accessory == EmptyView {
    /// 无尾部 overlay 的行（队列 / 标题+时长整行等）：整行 Button 自带亮带。
    init(identifier: String? = nil,
         accessibilityLabel: String? = nil,
         accessibilityValue: String? = nil,
         isSelected: Bool = false,
         delaysAction: Bool = true,
         footer: AnyView? = nil,
         footerTriggersAction: Bool = true,
         action: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.init(identifier: identifier,
                  accessibilityLabel: accessibilityLabel,
                  accessibilityValue: accessibilityValue,
                  isSelected: isSelected,
                  delaysAction: delaysAction,
                  footer: footer,
                  footerTriggersAction: footerTriggersAction,
                  action: action,
                  content: content,
                  accessory: { EmptyView() })
    }
}

/// 行壳的可选无障碍 value / 选中 traits（只挂在真正的行 Button 上，避免外层容器吞掉）。
private struct JZRowAccessibilityModifier: ViewModifier {
    let value: String?
    let selected: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if let value {
            content
                .accessibilityValue(value)
                .accessibilityAddTraits(selected ? .isSelected : [])
        } else if selected {
            content.accessibilityAddTraits(.isSelected)
        } else {
            content
        }
    }
}

/// 兼容旧调用名：等价于无 accessory 的 `JZRowShell`；新代码优先直接用 `JZRowShell`。
@MainActor
public struct JZRowButton<Label: View>: View {
    private let identifier: String?
    private let labelText: String?
    private let delaysAction: Bool
    private let footer: AnyView?
    private let footerTriggersAction: Bool
    private let action: () -> Void
    private let label: Label

    public init(identifier: String? = nil,
                accessibilityLabel: String? = nil,
                delaysAction: Bool = true,
                footer: AnyView? = nil,
                footerTriggersAction: Bool = true,
                action: @escaping () -> Void,
                @ViewBuilder label: () -> Label) {
        self.identifier = identifier
        self.labelText = accessibilityLabel
        self.delaysAction = delaysAction
        self.footer = footer
        self.footerTriggersAction = footerTriggersAction
        self.action = action
        self.label = label()
    }

    public var body: some View {
        JZRowShell(identifier: identifier,
                   accessibilityLabel: labelText,
                   delaysAction: delaysAction,
                   footer: footer,
                   footerTriggersAction: footerTriggersAction,
                   action: action) {
            label
        }
    }
}

import SwiftUI
import Foundation
import JZCore
import JZDomain
import JZUI

/// 搜索页顶部（U32；旧版 `SearchTabView` 搜索头同款）：
/// 自绘胶囊搜索框（放大镜 + 输入 + 清空 + 搜索）+ 4 段等宽分段范围条（综合/歌名/歌手/专辑，
/// 统一圆角容器 + 朱砂选中段）+ 结果态的「定位」胶囊（U34）。
/// 标识不变：`search.field` / `search.clear` / `search.submit`；范围胶囊 `search.scope.<raw>`（容器 id 已移除，见下）。
/// 无障碍（U12）：清空键补朗读标签；清空/搜索/范围胶囊/定位命中区 ≥44pt（视觉尺寸不变）；范围条横向可滚，
/// AX5 大字下不挤压截断（旧版 `scopeBar` 同款）。
public struct SearchHeader: View {
    @Bindable private var model: SearchModel
    private var focused: FocusState<Bool>.Binding
    private let showsLocate: Bool
    private let onLocate: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: SearchModel,
                focused: FocusState<Bool>.Binding,
                showsLocate: Bool = false,
                onLocate: @escaping () -> Void = {}) {
        self.model = model
        self.focused = focused
        self.showsLocate = showsLocate
        self.onLocate = onLocate
    }

    public var body: some View {
        VStack(spacing: Spacing.s) {
            searchFieldRow
            scopeRow
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    // MARK: - 自绘胶囊搜索框

    private var searchFieldRow: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            TextField("搜歌名、歌手、专辑", text: $model.input)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focused)
                .onSubmit { submit() }
                .accessibilityIdentifier("search.field")
            Button {
                // 旧版清空：清词并继续编辑（若提交后键盘已收，点清空重新聚焦，方便马上搜下一个词）。
                // M8-10：全局“点键盘外收起”会在同一触摸事件里先 resign，下一主循环再聚焦一次，
                // 避免清空后键盘被手势抢走（动作仍是“清空并继续编辑”）。
                model.clearInput()
                DispatchQueue.main.async { focused.wrappedValue = true }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: SearchLayout.hitTarget, height: SearchLayout.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .opacity(model.input.isEmpty ? 0 : 1)
            .disabled(model.input.isEmpty)
            .accessibilityHidden(model.input.isEmpty)
            .accessibilityLabel("清空")
            .accessibilityIdentifier("search.clear")
            Button {
                submit()
            } label: {
                Text("搜索")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, Spacing.xs)
                    .frame(minWidth: SearchLayout.hitTarget, minHeight: SearchLayout.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("search.submit")
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: SearchLayout.hitTarget)
        .background(Capsule().fill(Palette.surface))
        .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
    }

    // MARK: - 4 段等宽范围条（统一容器 + 朱砂选中段；44pt 命中，AX 不挤压）

    private var scopeRow: some View {
        // 注意：不要在外面套 ScrollView，也不要在容器上挂 `search.scope` 标识——
        // 容器标识会被 SwiftUI 继承给子按钮，盖掉每个段的 `search.scope.<raw>`（历史 UI 用例依赖）。
        HStack(spacing: Spacing.s) {
            scopePills
            if showsLocate {
                locateButton
            }
        }
    }

    private var scopePills: some View {
        HStack(spacing: 2) {
            ForEach(SearchScope.allCases, id: \.self) { scope in
                scopePill(scope)
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        )
    }

    private func scopePill(_ scope: SearchScope) -> some View {
        let selected = model.scope == scope
        return Button {
            model.scope = scope
        } label: {
            Text(scope.label)
                .font(Typography.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Palette.onAccent : Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: SearchLayout.hitTarget)
                .background {
                    if selected {
                        Capsule()
                            .fill(Palette.accent)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 2)
                            .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .animation(reduceMotion ? nil : .easeOut(duration: MotionPolicies.pressDownResponse),
                   value: selected)
        .accessibilityIdentifier("search.scope.\(scope.rawValue)")
        .accessibilityLabel(scope.label)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 结果态定位（U34）

    private var locateButton: some View {
        Button(action: onLocate) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "scope")
                    .font(Typography.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text("定位")
                    .font(Typography.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: 32)
            .background(Capsule().fill(Palette.accent.opacity(0.10)))
            .frame(minHeight: SearchLayout.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("定位到正在播放")
        .accessibilityHint("滚到当前播放的那首歌并闪一下；不在本列表会提示")
        .accessibilityIdentifier("search.locate")
    }

    /// G-1 / 8A 拍板：显式提交（「搜索」按钮或键盘回车）即收键盘，结果态不聚焦；
    /// 旧版 `SearchTabView` 搜索按钮先 `fieldFocused = false` 再搜，结果一屏可见。
    private func submit() {
        focused.wrappedValue = false
        Task { await model.submit() }
    }
}

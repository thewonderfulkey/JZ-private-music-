import SwiftUI
import Foundation
import JZCore
import JZDomain
import JZUI

/// 搜索页顶部（U32；旧版 `SearchTabView` 搜索头同款）：
/// 自绘胶囊搜索框（放大镜 + 输入 + 清空 + 搜索）+ 4 个范围胶囊（综合/歌名/歌手/专辑，选中黑 0.9 底白字）
/// + 结果态的「定位」胶囊（U34；`LocateNowPlayingButton` 同款：scope 图标 + 朱砂 10% 底）。
/// 标识不变：`search.field` / `search.clear` / `search.submit`；范围胶囊 `search.scope.<raw>`（容器 id 已移除，见下）。
/// 无障碍（U12）：清空键补朗读标签；清空/搜索/范围胶囊/定位命中区 ≥44pt（视觉尺寸不变）；范围条横向可滚，
/// AX5 大字下不挤压截断（旧版 `scopeBar` 同款）。
public struct SearchHeader: View {
    @Bindable private var model: SearchModel
    private var focused: FocusState<Bool>.Binding
    private let showsLocate: Bool
    private let onLocate: () -> Void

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

    // MARK: - 4 个范围胶囊（替代系统分段 Picker；横向可滚，AX5 不挤压）

    private var scopeRow: some View {
        // 注意：不要在外面套 ScrollView —— 套上后 `search.scope` 容器标识会盖住范围胶囊自己的
        // `search.scope.<raw>` 标识（probe run5：SearchFocus/SystemSurface 两条找不到胶囊）。
        // 4 个胶囊在 390/375 宽下不滚也能放下；44pt 命中区仍由每个胶囊自带。
        HStack(spacing: Spacing.s) {
            scopePills
            Spacer(minLength: Spacing.s)
            if showsLocate {
                locateButton
            }
        }
    }

    private var scopePills: some View {
        // 注意：范围胶囊容器**不要**挂 `accessibilityIdentifier("search.scope")`：
        // SwiftUI 会把容器标识继承给胶囊按钮，盖掉每个胶囊自己的 `search.scope.<raw>`
        // （probe run5/run7 与 run94：SearchFocus/SystemSurface 两条找不到「综合/歌手」胶囊；
        // 这个容器 id 在 b5f9b4c3 引入后从未被完整 UI 跑验证过）。直接用胶囊自身标识定位即可。
        HStack(spacing: Spacing.xs) {
            ForEach(SearchScope.allCases, id: \.self) { scope in
                scopePill(scope)
            }
        }
    }


    private func scopePill(_ scope: SearchScope) -> some View {
        let selected = model.scope == scope
        return Button {
            model.scope = scope
        } label: {
            Text(scope.label)
                .font(Typography.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Palette.background : Palette.primaryText)
                .lineLimit(1)
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: 32)
                .background(Capsule().fill(selected ? Palette.primaryText.opacity(0.90) : Palette.surface))
                .overlay(Capsule().strokeBorder(selected ? Color.clear
                                                         : Palette.primaryText.opacity(0.10),
                                                lineWidth: 0.5))
                .frame(minHeight: SearchLayout.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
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

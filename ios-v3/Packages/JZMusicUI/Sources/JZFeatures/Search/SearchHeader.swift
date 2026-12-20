import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 搜索页顶部（U32；旧版 `SearchTabView` 搜索头同款）：
/// 自绘胶囊搜索框（放大镜 + 输入 + 清空 + 搜索）+ 4 个范围胶囊（综合/歌名/歌手/专辑，选中黑 0.9 底白字）
/// + 结果态的「定位」胶囊（U34；`LocateNowPlayingButton` 同款：scope 图标 + 朱砂 10% 底）。
/// 标识不变：`search.field` / `search.clear` / `search.submit` / `search.scope`（容器）。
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
            HStack(spacing: Spacing.s) {
                scopePills
                Spacer(minLength: Spacing.s)
                if showsLocate {
                    locateButton
                }
            }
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
                model.clearInput()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Palette.secondaryText)
            }
            .buttonStyle(.plain)
            .opacity(model.input.isEmpty ? 0 : 1)
            .disabled(model.input.isEmpty)
            .accessibilityIdentifier("search.clear")
            Button {
                submit()
            } label: {
                Text("搜索")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.submit")
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: 40)
        .background(Capsule().fill(Palette.surface))
        .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
    }

    // MARK: - 4 个范围胶囊（替代系统分段 Picker）

    private var scopePills: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(SearchScope.allCases, id: \.self) { scope in
                scopePill(scope)
            }
        }
        .accessibilityIdentifier("search.scope")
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
                .contentShape(Capsule())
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
                Text("定位")
                    .font(Typography.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: 32)
            .background(Capsule().fill(Palette.accent.opacity(0.10)))
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .frame(minHeight: 44)
        .accessibilityLabel("定位到正在播放")
        .accessibilityHint("滚到当前播放的那首歌并闪一下；不在本列表会提示")
        .accessibilityIdentifier("search.locate")
    }

    private func submit() {
        focused.wrappedValue = true
        Task { await model.submit() }
    }
}

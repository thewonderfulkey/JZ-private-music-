import SwiftUI
import JZCore
import JZUI

/// 收藏心形（FR-FAV-001）：四处（播放页 / 搜索行 / MiniPlayer / 收藏页）共用同一外观。
/// 只管展示与回调，不持任何收藏状态 —— 已收藏与否由调用方从 `FavoriteModel` 读出后传入。
///
/// 旧版对齐（P8-A / C5）：
/// - 点击统一在这里给 `Haptics.favorite()`（调用方不要再重复给，避免双响）；
/// - 图标 22pt（`Typography.title`）、已收藏朱砂 / 未收藏次色；44pt 命中区不变；
/// - 心形切换：`.symbolEffect(.bounce, options: .nonRepeating, value: isFavorite)` +
///   `.contentTransition(.symbolEffect(.replace))` + `.bouncy(favoriteBounceDuration)`（Reduce Motion 关动画）；
/// - 按压走 `.jzPress`（旧版四处心形均为 0.95/0.78）。
public struct FavoriteButton: View {
    private let isFavorite: Bool
    private let identifier: String
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isFavorite: Bool, identifier: String, action: @escaping () -> Void) {
        self.isFavorite = isFavorite
        self.identifier = identifier
        self.action = action
    }

    public var body: some View {
        Button {
            Haptics.favorite()
            action()
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(Typography.title)
                .foregroundStyle(isFavorite ? Palette.accent : Palette.secondaryText)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.bounce, options: .nonRepeating, value: isFavorite && !reduceMotion)
                .animation(favoriteAnimation, value: isFavorite)
                .frame(width: FavoriteMetrics.hitSide, height: FavoriteMetrics.hitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(isFavorite ? "已收藏" : "收藏")
        .accessibilityIdentifier(identifier)
    }

    private var favoriteAnimation: Animation? {
        reduceMotion ? nil : .bouncy(duration: MotionPolicies.favoriteBounceDuration)
    }
}

private enum FavoriteMetrics {
    static let hitSide: CGFloat = 44
}

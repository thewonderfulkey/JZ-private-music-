import SwiftUI
import JZCore
import JZUI

/// 收藏心形外观（FR-FAV-001）：列表行 / 迷你条共用 `FavoriteButton`；播放页快捷心形走
/// `QuickActionsRow`（`PlayerVisualTuning.favoriteSize`，默认 20）。
/// 只管展示与回调，不持任何收藏状态 —— 已收藏与否由调用方从 `FavoriteModel` 读出后传入。
///
/// 旧版对齐（M8-6 T1；老板拍板 2026-12-21）：
/// - 列表行 16pt regular（旧版 `SongRow` `.system(size:16, weight:.regular)`）；迷你条 16pt medium
///   （旧版 `MiniPlayerBar` `.system(size:16, weight:.medium)`）；播放页 20pt（旧版 `.title3`）；
/// - 命中区统一 44×44（旧版 `minimumTapTarget` 44；迷你条 38×44 → 统一 44 满足无障碍）；
/// - 已收藏朱砂 / 未收藏次色；心形切换：`.symbolEffect(.bounce, options: .nonRepeating, value: isFavorite)` +
///   `.contentTransition(.symbolEffect(.replace))` + `.bouncy(favoriteBounceDuration)`（Reduce Motion 关动画）；
/// - 按压走 `.jzPress`（旧版列表/迷你心形均为 0.95/0.78）。
public struct FavoriteButton: View {
    /// 列表行（16 regular）与迷你条（16 medium）的字形差异；两处命中区都是 44×44。
    public enum GlyphStyle {
        case list
        case mini

        var font: Font {
            switch self {
            case .list:
                return TuningFont.font(family: .system,
                                       size: RowLayoutPolicy.heartGlyphList,
                                       weight: .regular,
                                       textStyle: .body)
            case .mini:
                return TuningFont.font(family: .system,
                                       size: RowLayoutPolicy.heartGlyphMini,
                                       weight: .medium,
                                       textStyle: .body)
            }
        }
    }

    private let isFavorite: Bool
    private let identifier: String
    private let style: GlyphStyle
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isFavorite: Bool,
                identifier: String,
                style: GlyphStyle = .list,
                action: @escaping () -> Void) {
        self.isFavorite = isFavorite
        self.identifier = identifier
        self.style = style
        self.action = action
    }

    public var body: some View {
        Button {
            Haptics.favorite()
            action()
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(style.font)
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
    static let hitSide: CGFloat = CGFloat(RowLayoutPolicy.heartHitSide)
}

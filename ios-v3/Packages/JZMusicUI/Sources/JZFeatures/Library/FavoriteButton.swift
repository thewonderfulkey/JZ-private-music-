import SwiftUI
import JZUI

/// 收藏心形（FR-FAV-001）：四处（播放页 / 搜索行 / MiniPlayer / 收藏页）共用同一外观。
/// 只管展示与回调，不持任何收藏状态 —— 已收藏与否由调用方从 `FavoriteModel` 读出后传入。
public struct FavoriteButton: View {
    private let isFavorite: Bool
    private let identifier: String
    private let action: () -> Void

    public init(isFavorite: Bool, identifier: String, action: @escaping () -> Void) {
        self.isFavorite = isFavorite
        self.identifier = identifier
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(Typography.body)
                .foregroundStyle(isFavorite ? Palette.accent : Palette.secondaryText)
                .frame(width: FavoriteMetrics.hitSide, height: FavoriteMetrics.hitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? "已收藏" : "收藏")
        .accessibilityIdentifier(identifier)
    }
}

private enum FavoriteMetrics {
    static let hitSide: CGFloat = 44
}

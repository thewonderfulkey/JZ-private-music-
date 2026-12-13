import Foundation
import SwiftUI
import JZCore
import JZUI

/// 列表唯一行组件（M5 计划 §2：收藏页 / 最近播放 / 搜索结果共用，不再各写一套）。
///
/// 布局约束：左侧「标题 + 副标题 + 时长」是**一个** Button，右侧心形是它的**兄弟** Button，
/// 两者并列、绝不嵌套 —— 点心形不会顺带触发整行播放（M5 反馈）。
public struct SongRow: View {
    private let track: DisplayedTrack
    private let identifier: String
    private let isFavorite: Bool
    private let favoriteIdentifier: String?
    private let onToggleFavorite: (() -> Void)?
    private let onTap: () -> Void

    public init(track: DisplayedTrack,
                identifier: String,
                isFavorite: Bool = false,
                favoriteIdentifier: String? = nil,
                onToggleFavorite: (() -> Void)? = nil,
                onTap: @escaping () -> Void) {
        self.track = track
        self.identifier = identifier
        self.isFavorite = isFavorite
        self.favoriteIdentifier = favoriteIdentifier
        self.onToggleFavorite = onToggleFavorite
        self.onTap = onTap
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onTap) {
                HStack(spacing: Spacing.m) {
                    titles
                    Spacer(minLength: Spacing.s)
                    Text(durationText)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                .contentShape(Rectangle())
                .padding(.vertical, Spacing.xs)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)

            // 心形只有拿到「回调 + identifier」时才出现：缺 identifier 无法被用例定位，不显示。
            if let onToggleFavorite, let favoriteIdentifier {
                FavoriteButton(isFavorite: isFavorite,
                               identifier: favoriteIdentifier,
                               action: onToggleFavorite)
            }
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(track.title)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Text(subtitle)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }

    /// 副标题 = 歌手 · 专辑 · 平台简称（平台简称复用 `SearchModel.shortName`，不另写一份映射）。
    private var subtitle: String {
        var parts = [track.artistLine]
        if !track.album.isEmpty {
            parts.append(track.album)
        }
        parts.append(SearchModel.shortName(track.platform))
        return parts.joined(separator: " · ")
    }

    private var durationText: String {
        guard track.duration > 0 else { return "--:--" }
        let total = Int(track.duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

import Foundation
import SwiftUI
import JZCore
import JZUI

/// 列表唯一行组件（M5 计划 §2：收藏页 / 最近播放 / 搜索结果共用，不再各写一套；M6 发现页详情行复用并扩展）。
///
/// 布局约束：左侧「序号(可选) + 封面(可选) + 标题 + 副标题 + 时长」是**一个** Button，右侧心形是它的**兄弟** Button，
/// 两者并列、绝不嵌套 —— 点心形不会顺带触发整行播放（M5 反馈）。
/// `rank` / `artworkURL` 是 M6 新增的可选参数（默认 nil）：既有搜索/收藏/最近/下载/导入调用点行为不变。
public struct SongRow: View {
    private let track: DisplayedTrack
    private let identifier: String
    private let isFavorite: Bool
    private let favoriteIdentifier: String?
    private let onToggleFavorite: (() -> Void)?
    private let onTap: () -> Void
    private let rank: Int?
    private let artworkURL: String?
    private let trailingText: String?
    private let accessibilityLabelOverride: String?

    /// 说明：`trailingText` / `accessibilityLabel` 是 M6-S2 新增的可选参数（默认 nil）：
    /// - `trailingText`：行尾附加文本（B 站整页热度 `215.6万热`），提供时替代时长显示；
    /// - `accessibilityLabel`：行朗读覆盖（B 站整页含热度），nil 时沿用原有「第 N 名 标题 歌手 / 标题 歌手」口径。
    /// 既有收藏/搜索/最近/下载/其他发现列表调用点省略这两个参数 → 行为逐字不变。
    public init(track: DisplayedTrack,
                identifier: String,
                isFavorite: Bool = false,
                favoriteIdentifier: String? = nil,
                onToggleFavorite: (() -> Void)? = nil,
                onTap: @escaping () -> Void,
                rank: Int? = nil,
                artworkURL: String? = nil,
                trailingText: String? = nil,
                accessibilityLabel: String? = nil) {
        self.track = track
        self.identifier = identifier
        self.isFavorite = isFavorite
        self.favoriteIdentifier = favoriteIdentifier
        self.onToggleFavorite = onToggleFavorite
        self.onTap = onTap
        self.rank = rank
        self.artworkURL = artworkURL
        self.trailingText = trailingText
        self.accessibilityLabelOverride = accessibilityLabel
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onTap) {
                HStack(spacing: Spacing.m) {
                    if let rank {
                        rankLabel(rank)
                    }
                    if let artworkURL {
                        artwork(artworkURL)
                    }
                    titles
                    Spacer(minLength: Spacing.s)
                    trailing
                }
                .contentShape(Rectangle())
                .padding(.vertical, Spacing.xs)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(rowAccessibilityLabel)
            .accessibilityIdentifier(identifier)

            // 心形只有拿到「回调 + identifier」时才出现：缺 identifier 无法被用例定位，不显示。
            if let onToggleFavorite, let favoriteIdentifier {
                FavoriteButton(isFavorite: isFavorite,
                               identifier: favoriteIdentifier,
                               action: onToggleFavorite)
            }
        }
    }

    /// 官方名次（榜单行）：前 3 用强调色，其余次色；等宽数字对齐；朗读并入整行 label。
    private func rankLabel(_ rank: Int) -> some View {
        Text("\(rank)")
            .font(Typography.caption.monospacedDigit())
            .foregroundStyle(rank <= DiscoverListMetrics.topRankCount
                             ? Palette.accent
                             : Palette.secondaryText)
            .frame(minWidth: DiscoverListMetrics.rankColumnWidth, alignment: .leading)
            .accessibilityHidden(true)
    }

    /// 行封面（44×44，圆角走 `Radius.row`）；图片加载/失败由 `RemoteImage` 显示占位。
    private func artwork(_ url: String) -> some View {
        RemoteImage(urlString: url, contentMode: .fill)
            .frame(width: DiscoverListMetrics.artworkSide,
                   height: DiscoverListMetrics.artworkSide)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            .accessibilityHidden(true)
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

    /// 行尾：有 `trailingText`（B 站热度）时替代时长；否则既有 `mm:ss` / `--:--` 行为不变。
    @ViewBuilder
    private var trailing: some View {
        if let trailingText {
            Text(trailingText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .lineLimit(1)
        } else {
            Text(durationText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    /// 行朗读 label：B 站整页用调用方传入的 `accessibilityLabel`（含热度）；否则榜单行
    /// 「第 N 名 标题 歌手」（`DiscoverCopy.chartRowLabel`），其余「标题 歌手」。
    /// 显式合并后，UI 用例可按 identifier + label CONTAINS 定位（既有收藏/最近/下载行的 label 仍含标题）。
    private var rowAccessibilityLabel: String {
        if let accessibilityLabelOverride {
            return accessibilityLabelOverride
        }
        if let rank {
            return DiscoverCopy.chartRowLabel(rank: rank, title: track.title, artist: track.artistLine)
        }
        return "\(track.title) \(track.artistLine)"
    }

    /// 副标题 = 歌手 · 专辑 · 平台简称（平台简称复用 `SearchModel.shortName`，不另写一份映射）。
    /// B 站榜行（合成行身份 `id.platform == "bilibili"`、`platform == .local`）来源写「B站」
    /// （`DiscoverCopy.biliSourceShort`），不显示被复用的 `.local` 占位；其他行不变。
    private var subtitle: String {
        var parts = [track.artistLine]
        if !track.album.isEmpty {
            parts.append(track.album)
        }
        let source = track.isBilibiliChartRow
            ? DiscoverCopy.biliSourceShort
            : SearchModel.shortName(track.platform)
        parts.append(source)
        return parts.joined(separator: " · ")
    }

    private var durationText: String {
        guard track.duration > 0 else { return "--:--" }
        let total = Int(track.duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

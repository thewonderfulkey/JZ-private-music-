import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 「我的歌单」模块横滑卡尺寸（旧版 `MyPlaylistCard`：300×100，左 100 封面 + 右面板）。
enum MyPlaylistCardMetrics {
    static let width: CGFloat = 300
    static let height: CGFloat = 100
    static let coverSide: CGFloat = 100
    static var panelWidth: CGFloat { width - coverSide }
    static let blurRadius: CGFloat = 16
    static let blurScale: CGFloat = 1.2
    static let scrimOpacity: Double = 0.42
    static let fallbackScrimOpacity: Double = 0.55
    static let badgeFillOpacity: Double = 0.22
    static let creatorOpacity: Double = 0.72
    static let metaOpacity: Double = 0.55
    static let chevronOpacity: Double = 0.92
}

/// 发现页「我的歌单」横滑卡（旧版 `MyPlaylistCard` 版式）：
/// 300×100 左封面（`effectiveCoverURL`，空/失败由 `RemoteImage` 给统一占位）+ 右面板（封面模糊底 + 深色遮罩；
/// 无封面纯深色兜底）+ 平台短胶囊 + 歌名 + 创建者 + `N 首 · 平台全名` + chevron。
///
/// 只读 `ImportedPlaylistSummary` 投影；封面只走现有 `RemoteImage` 管线（不新建缓存/不逐首搜索）。
@MainActor
struct PlaylistImportCard: View {
    let summary: ImportedPlaylistSummary

    var body: some View {
        HStack(spacing: 0) {
            artwork
            panel
        }
        .frame(width: MyPlaylistCardMetrics.width, height: MyPlaylistCardMetrics.height)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("打开歌单")
    }

    private var accessibilityText: String {
        "\(summary.name)，\(summary.songCount) 首，\(summary.platformDisplayName)"
    }

    // MARK: - 左封面（100×100）

    private var artwork: some View {
        ZStack {
            Color.black.opacity(MyPlaylistCardMetrics.fallbackScrimOpacity)
            RemoteImage(urlString: summary.coverURL, contentMode: .fill)
        }
        .frame(width: MyPlaylistCardMetrics.coverSide, height: MyPlaylistCardMetrics.height)
        .clipped()
    }

    // MARK: - 右面板（模糊底 + 文字 + chevron）

    private var panel: some View {
        ZStack(alignment: .bottomTrailing) {
            panelBackground
            VStack(alignment: .leading, spacing: 2) {
                Text(platformShortName)
                    .font(Typography.badge)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(MyPlaylistCardMetrics.badgeFillOpacity))
                    )
                Spacer(minLength: 2)
                Text(summary.name)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if !trimmedCreator.isEmpty {
                    Text(trimmedCreator)
                        .font(Typography.caption)
                        .foregroundStyle(Color.white.opacity(MyPlaylistCardMetrics.creatorOpacity))
                        .lineLimit(1)
                }
                Text(countPlatformLine)
                    .font(Typography.micro)
                    .foregroundStyle(Color.white.opacity(MyPlaylistCardMetrics.metaOpacity))
                    .lineLimit(1)
            }
            .padding(.leading, Spacing.s)
            .padding(.trailing, Spacing.xxl)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Image(systemName: "chevron.right")
                .font(Typography.caption)
                .foregroundStyle(Color.white.opacity(MyPlaylistCardMetrics.chevronOpacity))
                .padding(Spacing.s)
        }
        .frame(width: MyPlaylistCardMetrics.panelWidth, height: MyPlaylistCardMetrics.height)
        .clipped()
    }

    @ViewBuilder
    private var panelBackground: some View {
        if let coverURL = summary.coverURL {
            RemoteImage(urlString: coverURL, contentMode: .fill)
                .frame(width: MyPlaylistCardMetrics.panelWidth,
                       height: MyPlaylistCardMetrics.height)
                .scaleEffect(MyPlaylistCardMetrics.blurScale)
                .blur(radius: MyPlaylistCardMetrics.blurRadius)
                .overlay(Color.black.opacity(MyPlaylistCardMetrics.scrimOpacity))
        } else {
            Color.black.opacity(MyPlaylistCardMetrics.fallbackScrimOpacity)
        }
    }

    // MARK: - 文案投影（短名/全名/首数都走 JZCore 唯一源）

    private var platformShortName: String {
        summary.platformValue.map(PlatformText.shortName) ?? summary.platform
    }

    private var trimmedCreator: String {
        summary.creator.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var countPlatformLine: String {
        PlaylistImportCopy.metaLine(songCount: summary.songCount,
                                    platformName: summary.platformDisplayName,
                                    creator: "")
    }
}

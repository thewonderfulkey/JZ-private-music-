import SwiftUI
import JZCore
import JZUI

/// 识曲结果卡（FR-REC-006/007）：卡面 = 将要播放的那条（`result.main`）；
/// 无 `main` 时显示听到的候选 + 提示、不显示播放键（不给单曲/不给错歌入口）。
///
/// 标题/歌手/专辑/封面/播放键全部取 `RecognizeResult.main`（与播放页/队列/MiniPlayer 同源）；
/// 徽标只用 `result.mainBadge`（平台证据，字面量在 JZCore）；证据整行取 `result.evidence`。
@MainActor
struct RecognizeResultCard: View {
    let result: RecognizeResult
    private let isFavorite: Bool
    private let onToggleFavorite: () -> Void
    private let onPlay: () -> Void

    init(result: RecognizeResult,
         isFavorite: Bool = false,
         onToggleFavorite: @escaping () -> Void = {},
         onPlay: @escaping () -> Void) {
        self.result = result
        self.isFavorite = isFavorite
        self.onToggleFavorite = onToggleFavorite
        self.onPlay = onPlay
    }

    private var title: String { result.main?.title ?? result.heard.title }
    private var artist: String { result.main?.artistLine ?? result.heard.artistLine }
    private var album: String { result.main?.album ?? result.heard.album }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top, spacing: Spacing.m) {
                artwork
                info
                Spacer(minLength: Spacing.s)
                // T110：与华为识曲结果页一致——收藏心形 + 播放键（都只对 main 显示）。
                if result.main != nil {
                    FavoriteButton(isFavorite: isFavorite,
                                   identifier: "recognize.result.favorite") {
                        onToggleFavorite()
                    }
                    playButton
                }
            }
            Text(result.evidence)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("recognize.result.evidence")
            if result.main == nil {
                noPlayNote
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recognize.result.card")
    }

    // MARK: - 封面（U61：64 / 圆角 8；T7 `TrackArtwork` 统一固定槽位/兜底；无 main 时纸底占位 + 音符）

    @ViewBuilder
    private var artwork: some View {
        if let track = result.main {
            TrackArtwork(track: track,
                         side: RecognizeCardStyle.artworkSide,
                         cornerRadius: Radius.artwork)
                .overlay(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                    .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5))
                .accessibilityHidden(true)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                    .fill(Palette.background)
                Image(systemName: "music.note")
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.secondaryText)
            }
            .frame(width: RecognizeCardStyle.artworkSide,
                   height: RecognizeCardStyle.artworkSide)
            .clipShape(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5))
            .accessibilityHidden(true)
        }
    }

    // MARK: - 文本：标题 + 徽标 + 歌手 + 专辑（空则不显示）

    private var info: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(title)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier("recognize.result.title")
                if let badge = result.mainBadge, !badge.isEmpty {
                    badgeView(badge)
                }
            }
            if !artist.isEmpty {
                Text(artist)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("recognize.result.artist")
            }
            if !album.isEmpty {
                Text(album)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("recognize.result.album")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func badgeView(_ badge: String) -> some View {
        Text(badge)
            .font(Typography.badge)
            .foregroundStyle(Palette.accent)
            .fixedSize()
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .overlay(
                Capsule().strokeBorder(Palette.accent.opacity(RecognizeRowStyle.badgeBorderOpacity),
                                       lineWidth: RecognizeRowStyle.badgeLineWidth)
            )
            .accessibilityIdentifier("recognize.result.badge")
    }

    // MARK: - 播放键（仅 main != nil）

    private var playButton: some View {
        Button(action: onPlay) {
            Image(systemName: "play.circle.fill")
                .font(Typography.cardPlaySymbol)
                .foregroundStyle(Palette.accent)
                .frame(width: RecognizeRowStyle.hitTarget, height: RecognizeRowStyle.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(RecognizeCopy.playAccessibility)
        .accessibilityHint(Text(RecognizeA11y.playMainHint))
        .accessibilityIdentifier("recognize.result.play")
    }

    /// 无过闸结果：显示提示，不显示播放键（FR-REC-005/006）。
    private var noPlayNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: "play.slash")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(RecognizeCopy.noPlayableHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("recognize.result.hint")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recognize.result.noplay")
    }
}

private enum RecognizeCardStyle {
    static let artworkSide: CGFloat = 64
}

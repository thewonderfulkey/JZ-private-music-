import SwiftUI
import JZCore
import JZDomain
import JZUI

/// T106 分享面板（从播放页更多菜单「分享」弹出）：顶部歌曲信息 + 卡片/歌曲两模式。
/// 纸色 JZ 风，固定浅色令牌；卡片预览走 ShareCardView，歌曲走三档/确认/进度/失败。
@MainActor
public struct ShareSheet: View {
    private let model: ShareModel
    @Environment(\.dismiss) private var dismiss

    public init(model: ShareModel) {
        self.model = model
    }

    public var body: some View {
        ZStack {
            Palette.splashPaper.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                header
                if let track = model.track {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.l) {
                            trackCard(track)
                            modePicker
                            statusView
                            if model.mode == .card {
                                cardSection
                            } else {
                                songSection
                            }
                        }
                        .padding(.horizontal, Spacing.l)
                        .padding(.top, Spacing.s)
                        .padding(.bottom, Spacing.xl)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .preferredColorScheme(.light)
        .task { model.start() }
    }

    // MARK: - 顶栏

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(ShareCopy.panelTitle)
                .font(Typography.title)
                .foregroundStyle(Palette.splashInk)
                .accessibilityIdentifier("sheet.share")
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text(ShareCopy.close)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.splashAccent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.share.close")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    // MARK: - 歌曲信息（始终显示；卡片/歌曲两模式共用）

    private func trackCard(_ track: DisplayedTrack) -> some View {
        let content = ShareCardContent(track: track)
        let quality = model.selectedTier ?? model.downloadedQuality
        return HStack(alignment: .center, spacing: Spacing.m) {
            TrackArtwork(track: track, side: ShareSheetMetrics.artworkSide,
                         cornerRadius: Radius.artwork, identifier: "share.track.cover")
            VStack(alignment: .leading, spacing: ShareSheetMetrics.textLineGap) {
                Text(content.title)
                    .font(Typography.songTitle.weight(.semibold))
                    .foregroundStyle(Palette.splashInk)
                    .lineLimit(1)
                    .accessibilityIdentifier("share.track.title")
                Text(content.artist)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.splashInk.opacity(0.72))
                    .lineLimit(1)
                    .accessibilityIdentifier("share.track.artist")
                Text(content.albumLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.splashSecondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("share.track.album")
            }
            Spacer(minLength: Spacing.s)
            if let quality {
                VStack(spacing: ShareSheetMetrics.badgeGap) {
                    Text(ShareCopy.qualityBadge(quality))
                        .font(Typography.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.splashAccent)
                        .padding(.horizontal, ShareSheetMetrics.badgeHorizontal)
                        .padding(.vertical, ShareSheetMetrics.badgeVertical)
                        .background(
                            Capsule().fill(Palette.splashAccent.opacity(0.12))
                        )
                        .accessibilityIdentifier("share.song.tierBadge")
                    Text(quality.displayName)
                        .font(Typography.micro)
                        .foregroundStyle(Palette.splashSecondaryText)
                }
            }
        }
        .padding(Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Palette.splashSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Palette.splashInk.opacity(0.08), lineWidth: ShareSheetMetrics.hairline)
        )
    }

    // MARK: - 模式切换

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(ShareMode.allCases, id: \.rawValue) { mode in
                Button {
                    model.setMode(mode)
                } label: {
                    Text(mode.title)
                        .font(Typography.body.weight(.medium))
                        .foregroundStyle(model.mode == mode ? Palette.splashPaper : Palette.splashInk.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.s)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                                .fill(model.mode == mode ? Palette.splashAccent : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier(mode.identifier)
            }
        }
        .padding(Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Palette.splashSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Palette.splashInk.opacity(0.08), lineWidth: ShareSheetMetrics.hairline)
        )
    }

    // MARK: - 状态行（所有可观察状态共用）

    @ViewBuilder
    private var statusView: some View {
        if let text = model.statusText {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                if isBusy {
                    ProgressView()
                        .tint(Palette.splashAccent)
                } else if isConfirming {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.warning)
                }
                Text(text)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.splashInk.opacity(0.82))
                    .multilineTextAlignment(.leading)
                    .accessibilityIdentifier("share.status")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isBusy: Bool {
        if model.isPreparingCard { return true }
        if case .confirming = model.songFlow { return false }
        return model.mode == .song && model.isSongBusy
    }

    private var isConfirming: Bool {
        if case .confirming = model.songFlow { return true }
        return false
    }

    // MARK: - 卡片模式

    @ViewBuilder
    private var cardSection: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(ShareCopy.cardHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.splashSecondaryText)
            cardPreview
            Button {
                Task { await model.sendCard() }
            } label: {
                Text(ShareCopy.cardSend)
                    .font(Typography.body)
                    .frame(maxWidth: .infinity)
            }
            .jzPrimaryButton()
            .disabled(model.isPreparingCard)
            .accessibilityIdentifier("share.card.send")
        }
    }

    @ViewBuilder
    private var cardPreview: some View {
        if let content = model.cardContent {
            let ratio = CGFloat(SharePolicies.cardPointWidth / SharePolicies.cardPointHeight)
            Color.clear
                .aspectRatio(ratio, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    GeometryReader { geo in
                        let scale = geo.size.width / CGFloat(SharePolicies.cardPointWidth)
                        ShareCardView(content: content, coverData: model.coverData)
                            .frame(width: CGFloat(SharePolicies.cardPointWidth),
                                   height: CGFloat(SharePolicies.cardPointHeight))
                            .scaleEffect(scale, anchor: .topLeading)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Palette.splashInk.opacity(0.08),
                                      lineWidth: ShareSheetMetrics.hairline)
                )
                .shadow(color: Palette.splashInk.opacity(ShareSheetMetrics.previewShadowOpacity),
                        radius: ShareSheetMetrics.previewShadowRadius,
                        y: ShareSheetMetrics.previewShadowY)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("share.card.preview")
        }
    }

    // MARK: - 歌曲模式

    @ViewBuilder
    private var songSection: some View {
        switch model.songFlow {
        case .confirming:
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(spacing: Spacing.m) {
                    Button {
                        Task { await model.confirmTier() }
                    } label: {
                        Text(FailureCopy.downloadContinue)
                            .font(Typography.body)
                            .frame(maxWidth: .infinity)
                    }
                    .jzPrimaryButton()
                    .accessibilityIdentifier("share.song.confirm")

                    Button {
                        Task { await model.declineTier() }
                    } label: {
                        Text(FailureCopy.downloadCancel)
                            .font(Typography.body)
                            .frame(maxWidth: .infinity)
                    }
                    .jzSecondaryButton()
                    .accessibilityIdentifier("share.song.decline")
                }
            }
        case .downloading(let item):
            VStack(alignment: .leading, spacing: Spacing.m) {
                ProgressView(value: item.progress.fraction)
                    .tint(Palette.splashAccent)
                    .accessibilityIdentifier("share.song.progress")
                Button {
                    Task { await model.cancelSong() }
                } label: {
                    Text(FailureCopy.downloadCancel)
                        .font(Typography.body)
                        .frame(maxWidth: .infinity)
                }
                .jzSecondaryButton()
                .accessibilityIdentifier("share.song.cancel")
            }
        case .preparing, .verifying, .embedding, .sharing:
            VStack(alignment: .leading, spacing: Spacing.s) {
                ProgressView()
                    .tint(Palette.splashAccent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("share.song.progress")
        case .idle, .done, .failed, .qualityMismatch:
            tierList
        }
    }

    private var tierList: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(ShareCopy.songChooseQuality)
                .font(Typography.caption)
                .foregroundStyle(Palette.splashSecondaryText)
                .padding(.leading, Spacing.xs)
            if let downloaded = model.downloadedQuality {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.splashAccent)
                        .accessibilityHidden(true)
                    Text(ShareCopy.downloadedBanner(downloaded))
                        .font(Typography.caption.weight(.medium))
                        .foregroundStyle(Palette.splashAccent)
                        .accessibilityIdentifier("share.song.existing")
                }
                .padding(.leading, Spacing.xs)
            }
            VStack(spacing: 0) {
                ForEach(Array(QualityTier.allCases.enumerated()), id: \.element.rawValue) { index, tier in
                    Button {
                        Task { await model.selectTier(tier) }
                    } label: {
                        tierRow(tier)
                    }
                    .buttonStyle(.jzPress)
                    .disabled(model.isSongBusy)
                    .accessibilityIdentifier("share.song.tier.\(tier.rawValue)")
                    if index < QualityTier.allCases.count - 1 {
                        Rectangle()
                            .fill(Palette.splashInk.opacity(0.08))
                            .frame(height: ShareSheetMetrics.hairline)
                            .padding(.leading, ShareSheetMetrics.tierDividerInset)
                    }
                }
            }
            .background(Palette.splashSurface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Palette.splashInk.opacity(0.08), lineWidth: ShareSheetMetrics.hairline)
            )
        }
    }

    private func tierRow(_ tier: QualityTier) -> some View {
        let downloaded = model.downloadedQuality == tier
        return HStack(spacing: Spacing.m) {
            Text(ShareCopy.qualityBadge(tier))
                .font(Typography.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.splashAccent)
                .frame(width: ShareSheetMetrics.tierBadgeSide,
                       height: ShareSheetMetrics.tierBadgeSide)
                .background(
                    RoundedRectangle(cornerRadius: ShareSheetMetrics.tierBadgeRadius,
                                     style: .continuous)
                        .fill(Palette.splashAccent.opacity(0.14))
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ShareSheetMetrics.tierTextGap) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(tier.displayName)
                        .font(Typography.body.weight(.medium))
                        .foregroundStyle(Palette.splashInk)
                    if downloaded {
                        Text(ShareCopy.downloadedDirect)
                            .font(Typography.micro.weight(.semibold))
                            .foregroundStyle(Palette.splashAccent)
                            .padding(.horizontal, ShareSheetMetrics.badgeHorizontal)
                            .padding(.vertical, ShareSheetMetrics.badgeVertical)
                            .background(Capsule().fill(Palette.splashAccent.opacity(0.12)))
                    }
                }
                Text(FailureCopy.qualityHint(tier))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.splashSecondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: Spacing.s)
            Image(systemName: downloaded ? "checkmark.circle.fill" : "square.and.arrow.up")
                .font(Typography.body)
                .foregroundStyle(Palette.splashAccent)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: ShareSheetMetrics.tierRowHeight)
        .contentShape(Rectangle())
    }
}

private enum ShareSheetMetrics {
    static let artworkSide: CGFloat = 64
    static let textLineGap: CGFloat = 2
    static let badgeGap: CGFloat = 2
    static let badgeHorizontal: CGFloat = 6
    static let badgeVertical: CGFloat = 2
    static let hairline: CGFloat = 0.5
    static let previewShadowOpacity: Double = 0.16
    static let previewShadowRadius: CGFloat = 18
    static let previewShadowY: CGFloat = 8
    static let tierRowHeight: CGFloat = 64
    static let tierBadgeSide: CGFloat = 40
    static let tierBadgeRadius: CGFloat = 10
    static let tierDividerInset: CGFloat = 64
    static let tierTextGap: CGFloat = 2
}

import SwiftUI
import UIKit // gate-g02-ok 仅用于把封面字节解码为 UIImage 与 ImageRenderer 输出 PNG（不做业务/网络/文件）
import JZCore

/// T106 分享卡片（纸色 JZ 风，3:4 竖版）：封面为主视觉；背景用同一张封面模糊叠纸底，
/// 每首歌因封面而不同；封面缺失走设计好的占位。所有颜色/字体只走固定浅色令牌（G12）。
public struct ShareCardView: View {
    private let content: ShareCardContent
    private let coverData: Data?

    public init(content: ShareCardContent, coverData: Data?) {
        self.content = content
        self.coverData = coverData
    }

    public var body: some View {
        ZStack {
            Palette.splashPaper
            backdrop
            VStack(alignment: .leading, spacing: 0) {
                cover
                Spacer(minLength: ShareCardMetrics.coverGap)
                Text(content.title)
                    .font(Typography.title)
                    .foregroundStyle(Palette.splashInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                    .accessibilityIdentifier("share.card.title")
                Text(content.artist)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.splashInk.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, ShareCardMetrics.titleArtistGap)
                    .accessibilityIdentifier("share.card.artist")
                Text(content.albumLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.splashSecondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .padding(.top, ShareCardMetrics.artistAlbumGap)
                    .accessibilityIdentifier("share.card.album")
                Spacer(minLength: ShareCardMetrics.footerGap)
                footer
            }
            .padding(ShareCardMetrics.padding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    // MARK: - 背景 / 封面

    @ViewBuilder
    private var backdrop: some View {
        if let image = coverImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: ShareCardMetrics.width, height: ShareCardMetrics.height)
                .blur(radius: ShareCardMetrics.backdropBlur)
                .opacity(ShareCardMetrics.backdropOpacity)
                .overlay(Palette.splashPaper.opacity(ShareCardMetrics.paperWashOpacity))
                .clipped()
                .accessibilityHidden(true)
        } else {
            ZStack {
                Palette.splashPaper
                Circle()
                    .fill(Palette.splashAccent.opacity(ShareCardMetrics.placeholderWashOpacity))
                    .frame(width: ShareCardMetrics.placeholderCircle,
                           height: ShareCardMetrics.placeholderCircle)
                    .offset(x: ShareCardMetrics.placeholderOffsetX,
                            y: ShareCardMetrics.placeholderOffsetY)
                    .blur(radius: ShareCardMetrics.placeholderBlur)
            }
            .accessibilityHidden(true)
        }
    }

    private var cover: some View {
        let shape = RoundedRectangle(cornerRadius: ShareCardMetrics.coverRadius, style: .continuous)
        return ZStack {
            shape.fill(Palette.splashSurface)
            if let image = coverImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: ShareCardMetrics.coverSide, height: ShareCardMetrics.coverSide)
                    .clipped()
            } else {
                placeholderCover
            }
        }
        .frame(width: ShareCardMetrics.coverSide, height: ShareCardMetrics.coverSide)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Palette.splashInk.opacity(ShareCardMetrics.coverStrokeOpacity),
                                    lineWidth: ShareCardMetrics.coverStroke))
        .shadow(color: Palette.splashInk.opacity(ShareCardMetrics.coverShadowOpacity),
                radius: ShareCardMetrics.coverShadowRadius,
                y: ShareCardMetrics.coverShadowY)
        .accessibilityIdentifier("share.card.cover")
    }

    private var placeholderCover: some View {
        ZStack {
            Palette.splashSurface
            RoundedRectangle(cornerRadius: ShareCardMetrics.placeholderRingRadius,
                             style: .continuous)
                .stroke(Palette.splashAccent.opacity(ShareCardMetrics.placeholderRingOpacity),
                        lineWidth: ShareCardMetrics.placeholderRingWidth)
                .padding(ShareCardMetrics.placeholderRingInset)
            Image(systemName: "music.note")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.splashAccent.opacity(ShareCardMetrics.placeholderInkOpacity))
        }
        .accessibilityHidden(true)
    }

    private var coverImage: UIImage? {
        guard let coverData else { return nil }
        return UIImage(data: coverData)
    }

    // MARK: - 底部：来源 + JZ 音乐标识

    private var footer: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: ShareCardMetrics.sourceMarkGap) {
                Rectangle()
                    .fill(Palette.splashAccent)
                    .frame(width: ShareCardMetrics.accentRuleWidth,
                           height: ShareCardMetrics.accentRuleHeight)
                Text(content.sourceLine)
                    .font(Typography.micro.weight(.medium))
                    .foregroundStyle(Palette.splashSecondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("share.card.source")
            }
            Spacer(minLength: Spacing.s)
            Text(content.mark)
                .font(Typography.caption.weight(.semibold))
                .tracking(ShareCardMetrics.markTracking)
                .foregroundStyle(Palette.splashInk)
                .lineLimit(1)
                .accessibilityIdentifier("share.card.mark")
        }
    }
}

/// T106 卡片 PNG 渲染器（SwiftUI ImageRenderer；输出固定 1080×1440）。
@MainActor
public enum ShareCardImageRenderer {
    public static func render(content: ShareCardContent, coverData: Data?) -> Data? {
        let view = ShareCardView(content: content, coverData: coverData)
            .frame(width: CGFloat(SharePolicies.cardPointWidth),
                   height: CGFloat(SharePolicies.cardPointHeight))
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(SharePolicies.cardRenderScale)
        guard let image = renderer.uiImage else { return nil }
        return image.pngData()
    }
}

private enum ShareCardMetrics {
    static let width: CGFloat = CGFloat(SharePolicies.cardPointWidth)
    static let height: CGFloat = CGFloat(SharePolicies.cardPointHeight)
    static let padding: CGFloat = Spacing.xl
    static let coverSide: CGFloat = 264
    static let coverRadius: CGFloat = 20
    static let coverGap: CGFloat = Spacing.l
    static let titleArtistGap: CGFloat = Spacing.xs
    static let artistAlbumGap: CGFloat = Spacing.xs
    static let footerGap: CGFloat = Spacing.m
    static let sourceMarkGap: CGFloat = Spacing.s
    static let accentRuleWidth: CGFloat = 28
    static let accentRuleHeight: CGFloat = 2
    static let markTracking: CGFloat = 1.4
    static let coverStrokeOpacity: Double = 0.12
    static let coverStroke: CGFloat = 0.5
    static let coverShadowOpacity: Double = 0.14
    static let coverShadowRadius: CGFloat = 18
    static let coverShadowY: CGFloat = 8
    static let backdropBlur: CGFloat = 32
    static let backdropOpacity: Double = 0.62
    static let paperWashOpacity: Double = 0.72
    static let placeholderWashOpacity: Double = 0.10
    static let placeholderCircle: CGFloat = 260
    static let placeholderOffsetX: CGFloat = 120
    static let placeholderOffsetY: CGFloat = -140
    static let placeholderBlur: CGFloat = 28
    static let placeholderRingRadius: CGFloat = 26
    static let placeholderRingInset: CGFloat = 22
    static let placeholderRingOpacity: Double = 0.16
    static let placeholderRingWidth: CGFloat = 1
    static let placeholderInkOpacity: Double = 0.62
}

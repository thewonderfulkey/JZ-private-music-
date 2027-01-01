import SwiftUI
import UIKit // gate-g02-ok 仅用于把封面字节解码为 UIImage 与 ImageRenderer 输出 PNG（不做业务/网络/文件）
import JZCore

/// T114 分享卡片（老板 2027-01-01 选型 D2a「黑胶」）：
/// - 仿 App 发现页「最新单曲 / 我的歌单」卡：封面 + 模糊封面底 + 深色压暗 + 白字 + 来源小徽标；
/// - 封面缩到 200pt 居中，黑胶唱片从右侧滑出填空白（唱片纹 + 朱砂标签 + JZ 字）；
/// - 信息放大居中：来源徽标 → 歌名（霞鹜文楷，长歌名自动缩到两行）→ 歌手 → 专辑 → 朱砂短线；
/// - 底部居中「来自… · JZ 音乐」；无封面走深墨底 + 占位封面；每首底色随封面模糊变化。
/// 逻辑画布固定 360×480pt（`ShareCardImageRenderer` 3x → 1080×1440）；颜色/字体全部走固定令牌（G12）。
public struct ShareCardView: View {
    private let content: ShareCardContent
    private let coverData: Data?

    public init(content: ShareCardContent, coverData: Data?) {
        self.content = content
        self.coverData = coverData
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            backdrop
            vinyl
            cover
            info
        }
        .overlay(alignment: .bottom) {
            footer.padding(.bottom, ShareCardMetrics.footerBottom)
        }
        .frame(width: ShareCardMetrics.width, height: ShareCardMetrics.height,
               alignment: .topLeading)
        .clipped()
    }

    // MARK: - 背景（封面模糊 + 压暗 + 暗角；无封面深墨底）

    @ViewBuilder
    private var backdrop: some View {
        if let image = coverImage {
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: ShareCardMetrics.width * ShareCardMetrics.backdropScale,
                           height: ShareCardMetrics.height * ShareCardMetrics.backdropScale)
                    .blur(radius: ShareCardMetrics.backdropBlur)
                Color.black.opacity(ShareCardMetrics.scrimOpacity)
                RadialGradient(colors: [.clear,
                                        Color.black.opacity(0.34),
                                        Color.black.opacity(0.62)],
                               center: UnitPoint(x: 0.5, y: 0.3),
                               startRadius: ShareCardMetrics.vignetteStart,
                               endRadius: ShareCardMetrics.vignetteEnd)
            }
            .frame(width: ShareCardMetrics.width, height: ShareCardMetrics.height)
            .clipped()
            .accessibilityHidden(true)
        } else {
            Palette.shareCardBackdrop
                .frame(width: ShareCardMetrics.width, height: ShareCardMetrics.height)
                .accessibilityHidden(true)
        }
    }

    // MARK: - 黑胶唱片（右后方滑出）

    private var vinyl: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.10),
                                               Palette.shareCardBackdrop,
                                               Color.black],
                                      center: .center,
                                      startRadius: ShareCardMetrics.vinylFillStart,
                                      endRadius: ShareCardMetrics.vinylRadius))
            ForEach(0..<ShareCardMetrics.vinylGrooveCount, id: \.self) { index in
                let fraction = ShareCardMetrics.vinylGrooveStart
                    + ShareCardMetrics.vinylGrooveStep * CGFloat(index)
                let side = ShareCardMetrics.vinylSide * fraction
                Circle()
                    .strokeBorder(Color.white.opacity(0.05), lineWidth: 0.5)
                    .frame(width: side, height: side)
            }
            Circle()
                .fill(Palette.splashAccent)
                .frame(width: ShareCardMetrics.vinylLabelSide,
                       height: ShareCardMetrics.vinylLabelSide)
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                )
                .overlay(
                    Text(ShareCardMetrics.vinylLabelText)
                        .font(Typography.shareCardVinylLabel)
                        .tracking(1.2)
                        .foregroundStyle(Color.white.opacity(0.92))
                        .rotationEffect(.degrees(-10))
                )
            Circle()
                .fill(Palette.shareCardBackdrop)
                .frame(width: ShareCardMetrics.vinylHoleSide,
                       height: ShareCardMetrics.vinylHoleSide)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
        }
        .frame(width: ShareCardMetrics.vinylSide, height: ShareCardMetrics.vinylSide)
        .shadow(color: Color.black.opacity(0.55), radius: 22, y: 10)
        .offset(x: ShareCardMetrics.vinylOffsetX, y: ShareCardMetrics.vinylOffsetY)
        .accessibilityHidden(true)
    }

    // MARK: - 封面（200pt 居中偏左）

    private var cover: some View {
        let shape = RoundedRectangle(cornerRadius: ShareCardMetrics.coverRadius, style: .continuous)
        return ZStack {
            shape.fill(Palette.shareCardBackdrop)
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
        .overlay(shape.strokeBorder(Color.white.opacity(0.16),
                                    lineWidth: ShareCardMetrics.coverStroke))
        .shadow(color: Color.black.opacity(0.50),
                radius: ShareCardMetrics.coverShadowRadius,
                y: ShareCardMetrics.coverShadowY)
        .offset(x: ShareCardMetrics.coverOffsetX, y: ShareCardMetrics.coverOffsetY)
        .accessibilityIdentifier("share.card.cover")
    }

    private var placeholderCover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: ShareCardMetrics.placeholderRingRadius,
                             style: .continuous)
                .strokeBorder(Color.white.opacity(0.20),
                              lineWidth: ShareCardMetrics.placeholderRingWidth)
                .padding(ShareCardMetrics.placeholderRingInset)
            Image(systemName: "music.note")
                .font(Typography.shareCardNoteSymbol)
                .foregroundStyle(Color.white.opacity(0.36))
        }
        .accessibilityHidden(true)
    }

    private var coverImage: UIImage? {
        guard let coverData else { return nil }
        return UIImage(data: coverData)
    }

    // MARK: - 信息（居中：徽标 → 歌名 → 歌手 → 专辑 → 朱砂短线）

    private var info: some View {
        VStack(spacing: 0) {
            Text(content.source)
                .font(Typography.shareCardBadge)
                .tracking(0.3)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .padding(.horizontal, ShareCardMetrics.badgeHorizontal)
                .padding(.vertical, ShareCardMetrics.badgeVertical)
                .background(
                    RoundedRectangle(cornerRadius: ShareCardMetrics.badgeRadius,
                                     style: .continuous)
                        .fill(Color.white.opacity(0.20))
                )
            Text(content.title)
                .font(Typography.shareCardTitle)
                .tracking(ShareCardMetrics.titleTracking)
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .shadow(color: Color.black.opacity(0.45), radius: 8, y: 2)
                .padding(.top, ShareCardMetrics.titleTop)
                .accessibilityIdentifier("share.card.title")
            Text(content.artist)
                .font(Typography.shareCardArtist)
                .tracking(ShareCardMetrics.artistTracking)
                .foregroundStyle(Color.white.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, ShareCardMetrics.artistTop)
                .accessibilityIdentifier("share.card.artist")
            Text(content.albumLine)
                .font(Typography.shareCardAlbum)
                .tracking(ShareCardMetrics.albumTracking)
                .foregroundStyle(Color.white.opacity(0.64))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, ShareCardMetrics.albumTop)
                .accessibilityIdentifier("share.card.album")
            Capsule()
                .fill(Palette.splashAccent)
                .frame(width: ShareCardMetrics.accentRuleWidth,
                       height: ShareCardMetrics.accentRuleHeight)
                .padding(.top, ShareCardMetrics.accentRuleTop)
        }
        .frame(width: ShareCardMetrics.infoWidth)
        .frame(width: ShareCardMetrics.infoWidth, height: ShareCardMetrics.infoHeight,
               alignment: .center)
        .offset(x: ShareCardMetrics.infoOffsetX, y: ShareCardMetrics.infoOffsetY)
    }

    // MARK: - 底部：来源 · JZ 音乐（居中）

    private var footer: some View {
        HStack(spacing: ShareCardMetrics.footerGap) {
            Text(content.sourceLine)
                .font(Typography.shareCardSource)
                .tracking(0.3)
                .foregroundStyle(Color.white.opacity(0.64))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("share.card.source")
            Circle()
                .fill(Palette.splashAccent)
                .frame(width: ShareCardMetrics.footerDotSide,
                       height: ShareCardMetrics.footerDotSide)
            Text(content.mark)
                .font(Typography.shareCardMark)
                .tracking(2)
                .foregroundStyle(Color.white.opacity(0.95))
                .lineLimit(1)
                .accessibilityIdentifier("share.card.mark")
        }
    }
}

/// T114 卡片 PNG 渲染器（SwiftUI ImageRenderer；输出固定 1080×1440）。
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

/// T114 卡片尺寸/位置/透明度（逻辑点；样张 1080×1440 ÷ 3 = 这里的数值）。
private enum ShareCardMetrics {
    static let width: CGFloat = CGFloat(SharePolicies.cardPointWidth)
    static let height: CGFloat = CGFloat(SharePolicies.cardPointHeight)

    // 背景
    static let backdropScale: CGFloat = 1.25
    static let backdropBlur: CGFloat = 26
    static let scrimOpacity: Double = 0.60
    static let vignetteStart: CGFloat = 110
    static let vignetteEnd: CGFloat = 340

    // 黑胶唱片（右后方，从封面右侧滑出）
    static let vinylSide: CGFloat = 256.7
    static let vinylRadius: CGFloat = 128.3
    static let vinylFillStart: CGFloat = 10
    static let vinylLabelSide: CGFloat = 71.3
    static let vinylHoleSide: CGFloat = 5
    static let vinylLabelText = "JZ"
    static let vinylGrooveCount = 24
    static let vinylGrooveStart: CGFloat = 0.34
    static let vinylGrooveStep: CGFloat = 0.028
    static let vinylOffsetX: CGFloat = 174.7
    static let vinylOffsetY: CGFloat = 4

    // 封面
    static let coverSide: CGFloat = 200
    static let coverRadius: CGFloat = 7.3
    static let coverStroke: CGFloat = 0.5
    static let coverShadowRadius: CGFloat = 18
    static let coverShadowY: CGFloat = 12
    static let coverOffsetX: CGFloat = 70
    static let coverOffsetY: CGFloat = 39.3
    static let placeholderRingRadius: CGFloat = 8
    static let placeholderRingInset: CGFloat = 8
    static let placeholderRingWidth: CGFloat = 0.7

    // 信息块（区域：上 249.3 / 下 40.7）
    static let infoWidth: CGFloat = 306.7
    static let infoHeight: CGFloat = 190
    static let infoOffsetX: CGFloat = 26.7
    static let infoOffsetY: CGFloat = 249.3
    static let badgeHorizontal: CGFloat = 6.7
    static let badgeVertical: CGFloat = 2.7
    static let badgeRadius: CGFloat = 3
    static let titleTop: CGFloat = 7.3
    static let titleTracking: CGFloat = 1
    static let artistTop: CGFloat = 4.7
    static let artistTracking: CGFloat = 0.7
    static let albumTop: CGFloat = 2.7
    static let albumTracking: CGFloat = 0.3
    static let accentRuleTop: CGFloat = 8.7
    static let accentRuleWidth: CGFloat = 21.3
    static let accentRuleHeight: CGFloat = 1.33

    // 底部
    static let footerBottom: CGFloat = 14.7
    static let footerGap: CGFloat = 5.3
    static let footerDotSide: CGFloat = 1.67
}

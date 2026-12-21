import SwiftUI
import JZCore
import JZUI

/// 播放页封面态（P2-A / P7-A）：封面舞台（22 圆角/描边/阴影 + 双击看歌词）、提示、歌名、歌手、事实胶囊、4 快捷。
/// 间距/字号/尺寸全部读 `PlayerVisualTuning`；封面边长由 PlayerScreen 按屏宽/高算好传入（小屏自动缩小）。
@MainActor
struct CoverPane: View {
    private let model: PlayerModel
    private let favorites: FavoriteModel
    private let downloads: DownloadModel
    private let coverSide: CGFloat
    private let contentWidth: CGFloat
    private let onArtist: (String) -> Void
    private let onShowLyrics: () -> Void
    private let onToggleLyrics: () -> Void
    private let onSource: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?

    init(model: PlayerModel,
         favorites: FavoriteModel,
         downloads: DownloadModel,
         coverSide: CGFloat,
         contentWidth: CGFloat,
         onArtist: @escaping (String) -> Void,
         onShowLyrics: @escaping () -> Void,
         onToggleLyrics: @escaping () -> Void,
         onSource: @escaping () -> Void) {
        self.model = model
        self.favorites = favorites
        self.downloads = downloads
        self.coverSide = coverSide
        self.contentWidth = contentWidth
        self.onArtist = onArtist
        self.onShowLyrics = onShowLyrics
        self.onToggleLyrics = onToggleLyrics
        self.onSource = onSource
    }

    private var p: PlayerVisualTuning { tuning?.values.player ?? PlayerVisualTuning() }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            coverStage
                .padding(.top, CGFloat(p.coverTopGap))
            Spacer(minLength: 0)
            titleBlock
                .padding(.top, CGFloat(p.coverToTitleGap))
            if !factChips.isEmpty {
                chipsRow
                    .padding(.top, Spacing.s)
            }
            Spacer(minLength: 0)
            QuickActionsRow(model: model,
                            favorites: favorites,
                            downloads: downloads,
                            showsLyrics: false,
                            onToggleLyrics: onToggleLyrics,
                            onSource: onSource)
                .padding(.top, CGFloat(p.quickTopGap))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 封面舞台

    private var coverStage: some View {
        VStack(spacing: 0) {
            coverArtwork
            Text("双击封面看歌词")
                .font(TuningFont.font(family: .system, size: p.hintFontSize,
                                      weight: .regular, textStyle: .caption2))
                .foregroundStyle(Color.white.opacity(PlayerLayout.hintOpacity))
                .lineLimit(1)
                .padding(.top, CGFloat(p.hintTopGap))
        }
        .frame(maxWidth: .infinity)
    }

    /// 封面：`player.cover` + 双击进歌词（不响应单击）；AX role=button、label「封面，双击看歌词」、自定义动作「看歌词」。
    /// M8-6 T7：统一走 `TrackArtwork`（直读已有 URL/本地旁车 → 失败/为空走统一 `CoverResolver` → 占位）；
    /// 与列表/MiniPlayer/锁屏同一来源；不修改 `player.cover` 标识与无障碍语义。
    private var coverArtwork: some View {
        let corner = CGFloat(p.coverCornerRadius)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack {
            shape.fill(Color.white.opacity(0.08))
            if let track = model.current {
                TrackArtwork(track: track,
                             side: coverSide,
                             cornerRadius: corner)
            }
        }
        .frame(width: coverSide, height: coverSide)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(PlayerLayout.coverStrokeOpacity),
                                    lineWidth: PlayerLayout.coverStrokeWidth))
        .shadow(color: Color.black.opacity(PlayerLayout.coverShadowOpacity),
                radius: PlayerLayout.coverShadowRadius,
                y: PlayerLayout.coverShadowY)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onShowLyrics() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("封面，双击看歌词")
        .accessibilityHint("双击看歌词")
        .accessibilityAction(named: "看歌词") { onShowLyrics() }
        .accessibilityIdentifier("player.cover")
    }

    // MARK: - 歌名 / 歌手

    private var titleBlock: some View {
        VStack(spacing: 0) {
            Text(model.current?.title ?? "")
                .font(TuningFont.font(family: p.titleFontFamily,
                                      size: p.titleFontSize,
                                      weight: p.titleFontWeight,
                                      textStyle: .title1))
                .tracking(CGFloat(p.titleTracking))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .offset(y: CGFloat(p.titleOffsetY))
                .accessibilityIdentifier("player.title")

            Button {
                guard let keyword = model.artistKeyword else { return }
                onArtist(keyword)
            } label: {
                Text(model.current?.artistLine ?? "")
                    .font(TuningFont.font(family: p.artistFontFamily,
                                          size: p.artistFontSize,
                                          weight: p.artistFontWeight,
                                          textStyle: .title3))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.artistOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .offset(y: CGFloat(p.artistOffsetY))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .disabled(model.artistKeyword == nil)
            .opacity(model.artistKeyword == nil ? 0.5 : 1)
            .padding(.top, CGFloat(p.titleToArtistGap))
            .accessibilityLabel(model.current?.artistLine ?? "")
            .accessibilityHint("查看这位歌手的歌曲")
            .accessibilityIdentifier("player.artist")
        }
        .padding(.horizontal, Spacing.l)
    }

    // MARK: - 事实胶囊（只显示真实取得到的字段，取不到就省略，不写死假值）

    private var chipsRow: some View {
        let rowWidth = max(80, contentWidth - 48)
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Array(factChips.enumerated()), id: \.offset) { _, chip in
                    Text(chip)
                        .font(Typography.micro.weight(.medium))
                        .foregroundStyle(Color.white.opacity(PlayerLayout.chipTextOpacity))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(PlayerLayout.chipFillOpacity)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(PlayerLayout.chipStrokeOpacity),
                                                        lineWidth: 0.5))
                        .lineLimit(1)
                }
            }
            .frame(minWidth: rowWidth, minHeight: 24)
        }
        .scrollIndicators(.hidden)
        .frame(width: rowWidth)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("歌曲信息：" + factChips.joined(separator: "，"))
    }

    private var factChips: [String] {
        guard let track = model.current else { return [] }
        var chips: [String] = []
        if let audio = model.state.resolved {
            if audio.facts.container != .unknown {
                chips.append(audio.facts.container.rawValue.uppercased())
            }
            let kbps = audio.facts.measuredKbps
            if kbps > 0 { chips.append("\(kbps) kbps") }
        }
        // M8-6：事实胶囊也走平台短名唯一源（B 站榜行写「B站」，不写「本地文件」）。
        chips.append(PlatformText.shortName(for: track))
        if let audio = model.state.resolved, let quality = qualityChip(audio) {
            chips.append(quality)
        }
        if isDownloaded(track) { chips.append("已下载") }
        return chips
    }

    private func qualityChip(_ audio: ResolvedAudio) -> String? {
        if audio.facts.container.isLossless { return "无损" }
        let kbps = audio.facts.measuredKbps
        if kbps >= PlayerLayout.highBitrateKbps { return "320k 档" }
        if kbps > 0 { return "实测 \(kbps)kbps" }
        return nil
    }

    private func isDownloaded(_ track: DisplayedTrack) -> Bool {
        downloads.items.contains { $0.track.id == track.id && $0.status == .completed }
    }
}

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
    private let genre: GenreModel
    private let coverSide: CGFloat
    private let contentWidth: CGFloat
    private let onArtist: (String) -> Void
    private let onShowLyrics: () -> Void
    private let onToggleLyrics: () -> Void
    private let onSource: () -> Void
    private let onGenre: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?

    init(model: PlayerModel,
         favorites: FavoriteModel,
         downloads: DownloadModel,
         genre: GenreModel,
         coverSide: CGFloat,
         contentWidth: CGFloat,
         onArtist: @escaping (String) -> Void,
         onShowLyrics: @escaping () -> Void,
         onToggleLyrics: @escaping () -> Void,
         onSource: @escaping () -> Void,
         onGenre: @escaping () -> Void) {
        self.model = model
        self.favorites = favorites
        self.downloads = downloads
        self.genre = genre
        self.coverSide = coverSide
        self.contentWidth = contentWidth
        self.onArtist = onArtist
        self.onShowLyrics = onShowLyrics
        self.onToggleLyrics = onToggleLyrics
        self.onSource = onSource
        self.onGenre = onGenre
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
            genreRow
                .padding(.top, Spacing.s)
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

    // MARK: - 曲风胶囊（T81/T82：受控词表最多 8 个，按需换行；未知显示「未分类」；点按编辑）

    private var genreRow: some View {
        Button(action: onGenre) {
            FlowLayout(spacing: 6, alignment: .center) {
                ForEach(Array(displayedTagChips.enumerated()), id: \.offset) { _, chip in
                    genreChip(chip)
                }
            }
            .frame(minHeight: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel("曲风：" + displayedTagChips.joined(separator: "，"))
        .accessibilityHint("点按编辑曲风")
        .accessibilityIdentifier("player.genre")
    }

    /// T88：内容标签不足目标线（5 个）时，用现有技术事实补位，避免标签行显得空；
    /// 只补真实取得到的字段（容器/码率/平台/品质/已下载），不写死假值。
    private var displayedTagChips: [String] {
        let content = genre.displayTags
        guard content.count < GenrePolicies.targetMinimumTags else { return content }
        let downloaded = model.current.map { track in
            downloads.items.contains { $0.track.id == track.id && $0.status == .completed }
        } ?? false
        let technical = PlayerTechnicalFacts.chips(for: model.current,
                                                   audio: model.state.resolved,
                                                   downloaded: downloaded)
        var out = content
        for chip in technical where out.count < GenrePolicies.targetMinimumTags {
            if !out.contains(chip) { out.append(chip) }
        }
        return out
    }

    private struct ChipColors {
        let foreground: Color
        let fill: Color
        let stroke: Color
    }

    private func genreChip(_ chip: String) -> some View {
        let colors = Self.chipColors(for: chip)
        return Text(chip)
            .font(Typography.micro.weight(.medium))
            .foregroundStyle(colors.foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(colors.fill))
            .overlay(Capsule().strokeBorder(colors.stroke, lineWidth: 0.5))
            .lineLimit(1)
    }

    /// 类别配色：与 `GenreVocabulary` 五类一一对应；未知（未分类）用中性白胶囊。
    private static func chipColors(for tag: String) -> ChipColors {
        guard let tint = chipTint(for: tag) else {
            return ChipColors(foreground: Color.white.opacity(PlayerLayout.chipTextOpacity),
                              fill: Color.white.opacity(PlayerLayout.chipFillOpacity),
                              stroke: Color.white.opacity(PlayerLayout.chipStrokeOpacity))
        }
        return ChipColors(foreground: Color.white.opacity(PlayerLayout.chipTintTextOpacity),
                          fill: tint.opacity(PlayerLayout.chipTintFillOpacity),
                          stroke: tint.opacity(PlayerLayout.chipTintStrokeOpacity))
    }

    private static func chipTint(for tag: String) -> Color? {
        guard let category = GenreVocabulary.category(of: tag) else { return nil }
        switch category {
        case .genre: return Palette.genreGenre
        case .language: return Palette.genreLanguage
        case .era: return Palette.genreEra
        case .mood: return Palette.genreMood
        case .instrument: return Palette.genreInstrument
        }
    }
}

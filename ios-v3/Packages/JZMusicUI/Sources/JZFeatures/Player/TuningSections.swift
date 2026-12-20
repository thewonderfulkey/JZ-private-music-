import SwiftUI
import JZCore
import JZUI

/// 播放页 · 封面态可调项（老板调参：字放哪/多大/什么字体/封面多大/背景多暗）。
struct CoverTuningSections: View {
    @Bindable var store: UITuningStore

    var body: some View {
        TuningSectionTitle(text: "封面")
        TuningSliderRow(title: "封面边长", value: $store.values.player.coverMaxSide, range: 240...380, step: 2)
        TuningSliderRow(title: "封面圆角", value: $store.values.player.coverCornerRadius, range: 8...32, step: 1)
        TuningSliderRow(title: "封面距顶栏", value: $store.values.player.coverTopGap, range: -20...40, step: 1)

        TuningSectionTitle(text: "歌名")
        TuningPickerRow(title: "歌名·字体", options: TuningFontFamily.allCases,
                        selection: $store.values.player.titleFontFamily, label: { $0.displayName })
        TuningSliderRow(title: "歌名·字号", value: $store.values.player.titleFontSize, range: 20...38, step: 1)
        TuningPickerRow(title: "歌名·字重", options: TuningFontWeight.allCases,
                        selection: $store.values.player.titleFontWeight, label: { $0.displayName })
        TuningSliderRow(title: "歌名·字距", value: $store.values.player.titleTracking,
                        range: -1...3, step: 0.5, unit: "", decimals: 1)
        TuningSliderRow(title: "歌名·上下", value: $store.values.player.titleOffsetY, range: -30...30, step: 1)
        TuningSliderRow(title: "封面到歌名", value: $store.values.player.coverToTitleGap, range: 0...40, step: 1)

        TuningSectionTitle(text: "歌手 / 收藏")
        TuningPickerRow(title: "歌手·字体", options: TuningFontFamily.allCases,
                        selection: $store.values.player.artistFontFamily, label: { $0.displayName })
        TuningSliderRow(title: "歌手·字号", value: $store.values.player.artistFontSize, range: 12...24, step: 1)
        TuningPickerRow(title: "歌手·字重", options: TuningFontWeight.allCases,
                        selection: $store.values.player.artistFontWeight, label: { $0.displayName })
        TuningSliderRow(title: "歌手·上下", value: $store.values.player.artistOffsetY, range: -20...20, step: 1)
        TuningSliderRow(title: "歌名到歌手", value: $store.values.player.titleToArtistGap, range: 0...20, step: 1)
        TuningSliderRow(title: "收藏心大小", value: $store.values.player.favoriteSize, range: 16...30, step: 1)

        TuningSectionTitle(text: "快捷行（收藏/下载/歌词/音源）")
        TuningSliderRow(title: "快捷行上间距", value: $store.values.player.quickTopGap, range: 0...40, step: 1)
        TuningSliderRow(title: "快捷图标大小", value: $store.values.player.quickIconSize, range: 14...28, step: 1)
        TuningSliderRow(title: "快捷文字大小", value: $store.values.player.quickLabelSize, range: 9...14, step: 1)
        TuningSliderRow(title: "快捷图标到字", value: $store.values.player.quickLabelTopGap, range: 0...10, step: 1)
        TuningSliderRow(title: "快捷项高度", value: $store.values.player.quickHeight, range: 40...64, step: 1)

        TuningSectionTitle(text: "进度条")
        TuningSliderRow(title: "进度上间距", value: $store.values.player.progressTopGap, range: 0...40, step: 1)
        TuningSliderRow(title: "进度条粗细", value: $store.values.player.progressThickness, range: 1...8, step: 1)
        TuningSliderRow(title: "进度圆点大小", value: $store.values.player.progressThumbSize, range: 6...20, step: 1)
        TuningSliderRow(title: "时间文字大小", value: $store.values.player.timeFontSize, range: 9...16, step: 1)

        TuningSectionTitle(text: "控制行（模式/上一/播放/下一/队列）")
        TuningSliderRow(title: "控制上间距", value: $store.values.player.controlTopGap, range: 0...30, step: 1)
        TuningSliderRow(title: "播放键直径", value: $store.values.player.playDiameter, range: 48...80, step: 1)
        TuningSliderRow(title: "播放键图标", value: $store.values.player.playIconSize, range: 16...32, step: 1)
        TuningSliderRow(title: "传输图标大小", value: $store.values.player.transportIconSize, range: 16...30, step: 1)
        TuningSliderRow(title: "传输文字大小", value: $store.values.player.transportLabelSize, range: 9...14, step: 1)
        TuningSliderRow(title: "控制项间距", value: $store.values.player.controlSpacing, range: 8...40, step: 1)
        TuningSliderRow(title: "底部留白", value: $store.values.player.bottomPadding, range: 0...30, step: 1)

        TuningSectionTitle(text: "背景 / 顶栏 / 提示")
        TuningSliderRow(title: "背景模糊", value: $store.values.player.backdropBlur, range: 0...80, step: 2)
        TuningSliderRow(title: "顶部压暗", value: $store.values.player.backdropDimTop,
                        range: 0...0.6, step: 0.02, unit: "", decimals: 2)
        TuningSliderRow(title: "底部压暗", value: $store.values.player.backdropDimBottom,
                        range: 0.4...1, step: 0.02, unit: "", decimals: 2)
        TuningSliderRow(title: "顶栏标题字号", value: $store.values.player.topBarTitleSize, range: 11...20, step: 1)
        TuningSliderRow(title: "顶栏图标大小", value: $store.values.player.topBarIconSize, range: 14...26, step: 1)
        TuningSliderRow(title: "提示文字大小", value: $store.values.player.hintFontSize, range: 9...14, step: 1)
        TuningSliderRow(title: "提示上间距", value: $store.values.player.hintTopGap, range: 0...20, step: 1)
    }
}

/// 播放页 · 歌词态可调项。
struct LyricTuningSections: View {
    @Bindable var store: UITuningStore

    var body: some View {
        TuningSectionTitle(text: "当前行")
        TuningSliderRow(title: "当前行字号", value: $store.values.lyrics.fontSize, range: 16...34, step: 1)
        TuningSliderRow(title: "大字号档", value: $store.values.lyrics.largeFontSize, range: 20...40, step: 1)
        TuningSliderRow(title: "特大字号档", value: $store.values.lyrics.extraLargeFontSize, range: 24...48, step: 1)
        TuningPickerRow(title: "当前行字重", options: TuningFontWeight.allCases,
                        selection: $store.values.lyrics.currentWeight, label: { $0.displayName })
        TuningPickerRow(title: "当前行颜色", options: TuningColorRole.allCases,
                        selection: $store.values.lyrics.currentColor, label: { $0.displayName })
        TuningSliderRow(title: "行距（行内）", value: $store.values.lyrics.lineSpacing, range: 0...20, step: 1)
        TuningSliderRow(title: "左右边距", value: $store.values.lyrics.horizontalPadding, range: 0...48, step: 2)
        TuningSliderRow(title: "整体上下偏移", value: $store.values.lyrics.centerOffset, range: -60...80, step: 2)

        TuningSectionTitle(text: "其他行")
        TuningSliderRow(title: "其他行字号", value: $store.values.lyrics.otherFontSize, range: 12...26, step: 1)
        TuningSliderRow(title: "其他行透明度", value: $store.values.lyrics.otherOpacity,
                        range: 0.3...0.8, step: 0.01, unit: "", decimals: 2)

        TuningSectionTitle(text: "顶栏 / 元信息 / 自动回位")
        TuningSliderRow(title: "顶栏标题字号", value: $store.values.lyrics.topBarTitleSize, range: 12...20, step: 1)
        TuningSliderRow(title: "元信息字号", value: $store.values.lyrics.metaFontSize, range: 10...16, step: 1)
        TuningSliderRow(title: "偏移按钮高度", value: $store.values.lyrics.offsetButtonHeight, range: 28...44, step: 1)
        TuningSliderRow(title: "自动回位秒数", value: $store.values.lyrics.autoReturnSeconds,
                        range: 2...8, step: 0.5, unit: "s", decimals: 1)
    }
}

/// 全局（底栏 / 迷你条 / 列表行）可调项 + 实时小预览。
struct ChromeTuningSections: View {
    @Bindable var store: UITuningStore
    let model: PlayerModel
    let favorites: FavoriteModel

    var body: some View {
        TuningSectionTitle(text: "实时预览（用真实组件）")
        ChromeTuningPreview(model: model, favorites: favorites)

        TuningSectionTitle(text: "底栏")
        TuningSliderRow(title: "底栏高度", value: $store.values.chrome.tabBarHeight, range: 48...68, step: 1)
        TuningSliderRow(title: "底栏图标", value: $store.values.chrome.tabIconSize, range: 16...24, step: 1)
        TuningSliderRow(title: "底栏文字", value: $store.values.chrome.tabLabelSize, range: 9...14, step: 1)
        TuningSliderRow(title: "选中胶囊高度", value: $store.values.chrome.tabPillHeight, range: 28...44, step: 1)
        TuningSliderRow(title: "选中胶囊透明度", value: $store.values.chrome.tabPillOpacity,
                        range: 0.04...0.2, step: 0.01, unit: "", decimals: 2)

        TuningSectionTitle(text: "迷你播放条")
        TuningSliderRow(title: "迷你条高度", value: $store.values.chrome.miniHeight, range: 48...68, step: 1)
        TuningSliderRow(title: "迷你条封面", value: $store.values.chrome.miniCoverSide, range: 36...52, step: 1)
        TuningSliderRow(title: "迷你条圆角", value: $store.values.chrome.miniCornerRadius, range: 8...18, step: 1)
        TuningSliderRow(title: "迷你条左右留白", value: $store.values.chrome.miniHorizontalInset, range: 0...16, step: 1)
        TuningSliderRow(title: "迷你条歌名", value: $store.values.chrome.miniTitleSize, range: 12...18, step: 1)
        TuningSliderRow(title: "迷你条歌手", value: $store.values.chrome.miniSubtitleSize, range: 10...14, step: 1)
        TuningSliderRow(title: "迷你条进度线", value: $store.values.chrome.miniProgressHeight, range: 1...4, step: 1)
        TuningSliderRow(title: "迷你条按钮", value: $store.values.chrome.miniButtonSide, range: 36...52, step: 1)

        TuningSectionTitle(text: "列表行")
        TuningSliderRow(title: "行高", value: $store.values.chrome.rowMinHeight, range: 56...88, step: 1)
        TuningSliderRow(title: "行封面", value: $store.values.chrome.rowArtworkSide, range: 40...64, step: 1)
        TuningSliderRow(title: "行封面圆角", value: $store.values.chrome.rowArtworkRadius, range: 4...16, step: 1)
        TuningSliderRow(title: "行歌名", value: $store.values.chrome.rowTitleSize, range: 14...20, step: 1)
        TuningSliderRow(title: "行副行", value: $store.values.chrome.rowSubtitleSize, range: 12...18, step: 1)
        TuningSliderRow(title: "行元信息", value: $store.values.chrome.rowMetaSize, range: 10...15, step: 1)
    }
}

/// 全局调参的实时预览：两条真实列表行 + 真实迷你条 + 真实底栏（同一套组件/同一份调参值）。
struct ChromeTuningPreview: View {
    let model: PlayerModel
    let favorites: FavoriteModel
    @State private var previewTab = "discover"

    var body: some View {
        VStack(spacing: 0) {
            if let track = model.current {
                SongRow(track: track,
                        identifier: "tuning.preview.row1",
                        isFavorite: favorites.isFavorite(track.id),
                        favoriteIdentifier: "tuning.preview.fav",
                        onToggleFavorite: {},
                        onTap: {})
                    .padding(.horizontal, Spacing.l)
                SongRow(track: track,
                        identifier: "tuning.preview.row2",
                        isFavorite: false,
                        favoriteIdentifier: nil,
                        onToggleFavorite: nil,
                        onTap: {})
                    .padding(.horizontal, Spacing.l)
            } else {
                Text("先播放一首歌，这里会显示真实列表行 / 迷你条预览")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Spacer(minLength: 0)
            if model.current != nil {
                MiniPlayerBar(player: model, favorites: favorites)
                    .padding(.horizontal, Spacing.s)
                    .padding(.bottom, Spacing.xs)
            }
            JZTabBar(items: AppTab.barItems, selection: $previewTab, badgeCount: 2)
        }
        .frame(height: 268)
        .background(Palette.background)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
    }
}

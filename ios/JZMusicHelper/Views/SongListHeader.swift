import SwiftUI

// MARK: - 本页搜索的两段式状态（2026-11-27 老板纠正后重做）
//
// 老板口径（原话大意）：**「zh」还没敲完、回车还没按，列表就被清空了**——不对。
// 正确行为是：输入过程中**只改文字、不过滤**；按键盘上的「搜索/回车」才把关键词应用到列表。
//
// 所以搜索词有两份：
//   · `typed`     —— 输入框里正在打的字（每敲一下就变，但**不影响列表**）
//   · `committed` —— 已经按过回车的关键词（列表只认这一份）
// 列表过滤、计数行、"没匹配"提示、播放范围，全部只看 `committed`。
//
// 「空结果不是死路」也靠这里保证：`clear()` 会同时清掉两份，
// 输入框（常驻在头部）里那行字也一并清空，列表立刻回到全量。

// MARK: - 歌曲集合页的头部：**零件**，不是模板（2026-12-10 老板改口径）
//
// 老板原话（2026-12-10 15:07）：「放弃 session-7518a168… 里完全全局的改动，改用
// 部分全局部分定制的方式，这样主题大概一样但是每个页面又有特色区分」。
//
// 上一版把 9 个页面全塞进一个 `SongListHeader`（`extra` / `leading` / `metaText` /
// `showsPlayAll` 四个开关），结果「谁在按钮左边、谁在按钮上面」由模板替每页决定，
// 改一页就动九页。这一版把它拆成零件：
//
//   · `PlayAllButtons`   —— 播放全部 / 随机（**行为与外观一字未动**）
//   · `SongActionRow`    —— 只负责这一行的排布：[前置件] 播放全部 随机，永远靠左
//   · `SongHeaderCaption`—— 按钮行下面那行小字（共 N 首 / 来源）
//   · `SongHeaderSearch` —— 本页搜索框 + 筛选计数
//   · `SongHeaderStack`  —— 把上面几块竖着摞起来，只管间距与纸底
//
// 每个页面自己决定第一块放什么（平台标 / 期数胶囊 / 封面卡 / 头像 / 什么都不放），
// 也自己决定信息块与按钮行谁上谁下。**布局是页面的事，零件只管一致的那部分。**

/// 列表内搜索框：胶囊 + 放大镜 + 清除 + 键盘「搜索」键
struct ListSearchField: View {

    @Binding var state: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"

    var body: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $state.typed)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                // 实时过滤（老板第二次口径）：每敲一下就走；「搜索」键只是顺手收键盘
                .submitLabel(.search)
                .onSubmit { KeyboardDismiss.dismiss() }
                .accessibilityLabel(placeholder)
            if !state.typed.isEmpty || state.isFiltering {
                Button {
                    state.clear()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                        .frame(width: 28, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("清除搜索")
                // 2026-12-10：清除键随输入出现/消失，给它一个缩放淡入，别"啪"地跳出来
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        // 只在"有没有字"变化时动，避免每敲一个字整条搜索框都跟着弹
        .animation(.easeOut(duration: 0.16), value: state.typed.isEmpty)
        .padding(.leading, Tokens.Spacing.s)
        .padding(.trailing, Tokens.Spacing.xxs)
        .frame(minHeight: 38)
        .background(Capsule().fill(Tokens.Palette.paperElevated))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}

// MARK: - 零件：按钮行（[前置件] 播放全部 随机）

/// 页头里「播放全部 / 随机」那一行。**只排这一行**，不决定页面结构。
///
/// 老板 2026-12-10：「播放全部和随机设置为靠左」，并且要能在这两个键**前面**放东西：
/// 酷我/网易榜放平台小标、B站榜放期数胶囊。所以前置件是一个插槽，页面给什么放什么。
///
/// 口径（与 `PlayAllButtons` 一致，一个字没改）：
///   · 整行靠左；两个键按内容取宽、任何情况下不压缩（压缩只发生在左边那行文案上）
///   · 可点区域 44pt；`compact` 只缩内边距与高度，**字号与文字不动**
struct SongActionRow<Leading: View>: View {

    var isEnabled: Bool = true
    var compact: Bool = false
    var onPlayAll: () -> Void
    var onShuffle: () -> Void
    /// 与按钮同排、在它们左边的件（平台标 / 期数胶囊）
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s) {
            leading()
            PlayAllButtons(isEnabled: isEnabled, compact: compact) {
                onPlayAll()
            } onShuffle: {
                onShuffle()
            }
            Spacer(minLength: Tokens.Spacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SongActionRow where Leading == EmptyView {

    /// 前面什么都不放（收藏 / 我的歌单 / 其余列表页）
    init(isEnabled: Bool = true,
         compact: Bool = false,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void) {
        self.init(isEnabled: isEnabled,
                  compact: compact,
                  onPlayAll: onPlayAll,
                  onShuffle: onShuffle,
                  leading: { EmptyView() })
    }
}

// MARK: - 零件：按钮行下面那行小字

/// 「共 100 首 · 酷我官方榜 · 每日更新」这类副行。
/// 放按钮下面而不是挤在按钮右边：右边一旦同时有长文案和期数胶囊，两边互相压。
struct SongHeaderCaption: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 零件：本页搜索框 + 筛选计数

/// 本页搜索框（+ 只有筛选时才出现的计数行）。所有列表页共用这一份。
struct SongHeaderSearch: View {

    @Binding var search: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"
    /// 过滤后还剩几首
    var shownCount: Int? = nil
    /// 整页多少首
    var totalCount: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            ListSearchField(state: $search, placeholder: placeholder)

            // 没搜索词时不显示计数行（标题块里已有「N 首」），只有筛选时才出现
            if let shownCount, let totalCount,
               let text = SongListFilter.filteredMetaText(shown: shownCount,
                                                           total: totalCount,
                                                           query: search.committed) {
                Text(text)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - 零件：头部竖向容器（只管间距与纸底）

/// 页面把头部件竖着摞进来即可：间距、左右边距、吸顶用的不透明纸底都在这里，
/// **顺序和内容由页面决定**（这就是「部分定制」）。
struct SongHeaderStack<Content: View>: View {

    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            content()
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.xs)
        // 吸顶时要盖住下面滚过去的行：必须是不透明底色
        .background(Tokens.Palette.paper)
    }
}

// MARK: - 零件：榜单页的平台标（2026-12-10 第三版：真形状 + 我们的底色）
//
// 老板（15:46 三张截图）：「酷我和网易热歌榜点击查看全部后 logo 封面显示的大小和排版都不对，
// 你参考我的收藏页面以及我的歌单，这两个都挺好的」；「网易云是一笔画成的那个样子，
// 参考网易云音乐 app 和酷我音乐 app，但是背景不要照抄，要适配我们的主题」。
//
// 所以这一版：
//   · 尺寸 / 排版 = 收藏页那一套（96pt 方块 + 右边标题与副行 + 两个键在下一行）；
//   · 形状 = 官方图标**矢量化**（网易云：白色一笔画；酷我：橙色 K + 外圈 + 蓝色音符）；
//   · 底色 = 不抄红圆底与黄底，统一用本项目的 `paperElevated` 方块 + 一道细描边；
//   · 点集是 0..100 归一化的多边形，`BrandMarkShape` 用 Catmull-Rom 化成平滑闭合曲线
//     （直接连折线在 96pt 下看得出来是"多段线"）。
//
// 点集来源：仓库内 `services/netease-api/public/static/neteaselogo.png` 与酷我音乐 App Store
// 图标，用 `cv2.findContours` 提取后按各自包围盒归一化。**别手改这些数字**，要改就重新提。

/// 平台标的几何常量与点集（0..100 归一化）
private enum BrandMark {

    /// 酷我外圈：拟合椭圆。原图标右下角被 HiFi 角标压出一道缺口，真 logo 是闭合的，
    /// 所以这里用椭圆描边而不是照抄带缺口的轮廓。
    static let kuwoRingCX: CGFloat = 50.17
    static let kuwoRingCY: CGFloat = 52.82
    /// 半径按「外径 - 半个线宽」取，描边才是骑在原轮廓线上
    static let kuwoRingRX: CGFloat = 43.49
    static let kuwoRingRY: CGFloat = 44.41
    static let kuwoRingThickness: CGFloat = 5.61

    /// 网易云：一笔画（外圈 + 右上小旗 + 中心小圈），第二个多边形是闭合处的小孔
    static let netease: [[CGPoint]] = [
            [CGPoint(x: 63.31, y: 9.61), CGPoint(x: 58.56, y: 11.13), CGPoint(x: 54.2, y: 15.03), CGPoint(x: 52.31, y: 19.78), CGPoint(x: 52.37, y: 24.53), CGPoint(x: 52.44, y: 28.73), CGPoint(x: 47.96, y: 30.52), CGPoint(x: 43.2, y: 33.33), CGPoint(x: 38.82, y: 37.68), CGPoint(x: 36.01, y: 42.43), CGPoint(x: 34.61, y: 47.18), CGPoint(x: 34.38, y: 51.93), CGPoint(x: 35.34, y: 56.69), CGPoint(x: 37.8, y: 61.44), CGPoint(x: 42.1, y: 65.65), CGPoint(x: 46.85, y: 67.92), CGPoint(x: 51.6, y: 68.51), CGPoint(x: 56.35, y: 67.71), CGPoint(x: 61.1, y: 65.21), CGPoint(x: 65.07, y: 60.77), CGPoint(x: 66.99, y: 56.02), CGPoint(x: 67.47, y: 51.27), CGPoint(x: 66.79, y: 46.52), CGPoint(x: 65.52, y: 41.77), CGPoint(x: 65.11, y: 37.72), CGPoint(x: 69.5, y: 39.37), CGPoint(x: 74.0, y: 43.54), CGPoint(x: 76.82, y: 48.29), CGPoint(x: 78.25, y: 53.04), CGPoint(x: 78.62, y: 57.79), CGPoint(x: 77.97, y: 62.54), CGPoint(x: 76.22, y: 67.29), CGPoint(x: 73.03, y: 72.04), CGPoint(x: 68.51, y: 76.24), CGPoint(x: 63.76, y: 79.1), CGPoint(x: 59.01, y: 80.87), CGPoint(x: 54.25, y: 81.81), CGPoint(x: 49.5, y: 81.95), CGPoint(x: 44.75, y: 81.31), CGPoint(x: 40.0, y: 79.85), CGPoint(x: 35.25, y: 77.42), CGPoint(x: 30.51, y: 73.75), CGPoint(x: 26.46, y: 69.06), CGPoint(x: 23.76, y: 64.31), CGPoint(x: 22.07, y: 59.56), CGPoint(x: 21.23, y: 54.81), CGPoint(x: 21.16, y: 50.06), CGPoint(x: 21.86, y: 45.3), CGPoint(x: 23.43, y: 40.55), CGPoint(x: 25.99, y: 35.8), CGPoint(x: 29.86, y: 31.08), CGPoint(x: 34.59, y: 27.23), CGPoint(x: 39.33, y: 24.63), CGPoint(x: 42.16, y: 20.66), CGPoint(x: 39.33, y: 16.85), CGPoint(x: 34.59, y: 17.72), CGPoint(x: 29.83, y: 20.4), CGPoint(x: 25.1, y: 24.1), CGPoint(x: 20.83, y: 28.73), CGPoint(x: 17.65, y: 33.48), CGPoint(x: 15.4, y: 38.23), CGPoint(x: 13.89, y: 42.98), CGPoint(x: 13.03, y: 47.73), CGPoint(x: 12.82, y: 52.49), CGPoint(x: 13.15, y: 57.24), CGPoint(x: 14.11, y: 61.99), CGPoint(x: 15.74, y: 66.74), CGPoint(x: 18.13, y: 71.49), CGPoint(x: 21.47, y: 76.24), CGPoint(x: 25.86, y: 80.78), CGPoint(x: 30.61, y: 84.35), CGPoint(x: 35.36, y: 86.9), CGPoint(x: 40.11, y: 88.68), CGPoint(x: 44.86, y: 89.78), CGPoint(x: 49.61, y: 90.26), CGPoint(x: 54.36, y: 90.14), CGPoint(x: 59.12, y: 89.4), CGPoint(x: 63.87, y: 88.03), CGPoint(x: 68.62, y: 85.92), CGPoint(x: 73.37, y: 82.99), CGPoint(x: 78.07, y: 78.89), CGPoint(x: 81.85, y: 74.14), CGPoint(x: 84.42, y: 69.39), CGPoint(x: 86.04, y: 64.64), CGPoint(x: 86.85, y: 59.89), CGPoint(x: 86.92, y: 55.14), CGPoint(x: 86.26, y: 50.39), CGPoint(x: 84.77, y: 45.64), CGPoint(x: 82.35, y: 40.88), CGPoint(x: 78.63, y: 36.15), CGPoint(x: 73.92, y: 32.31), CGPoint(x: 69.17, y: 29.93), CGPoint(x: 64.42, y: 28.62), CGPoint(x: 61.22, y: 25.97), CGPoint(x: 60.57, y: 21.22), CGPoint(x: 64.09, y: 17.83), CGPoint(x: 68.84, y: 19.8), CGPoint(x: 73.56, y: 20.24), CGPoint(x: 75.43, y: 15.91), CGPoint(x: 71.93, y: 11.7), CGPoint(x: 67.18, y: 9.75)],
            [CGPoint(x: 54.59, y: 37.24), CGPoint(x: 55.01, y: 37.35), CGPoint(x: 55.37, y: 37.59), CGPoint(x: 55.65, y: 37.95), CGPoint(x: 55.88, y: 38.4), CGPoint(x: 56.07, y: 38.9), CGPoint(x: 56.23, y: 39.45), CGPoint(x: 56.39, y: 40.0), CGPoint(x: 56.55, y: 40.55), CGPoint(x: 56.7, y: 41.1), CGPoint(x: 56.86, y: 41.66), CGPoint(x: 57.02, y: 42.21), CGPoint(x: 57.17, y: 42.76), CGPoint(x: 57.33, y: 43.31), CGPoint(x: 57.49, y: 43.87), CGPoint(x: 57.65, y: 44.42), CGPoint(x: 57.8, y: 44.97), CGPoint(x: 57.96, y: 45.52), CGPoint(x: 58.11, y: 46.08), CGPoint(x: 58.26, y: 46.63), CGPoint(x: 58.4, y: 47.18), CGPoint(x: 58.55, y: 47.73), CGPoint(x: 58.68, y: 48.29), CGPoint(x: 58.8, y: 48.84), CGPoint(x: 58.92, y: 49.39), CGPoint(x: 59.01, y: 49.94), CGPoint(x: 59.08, y: 50.5), CGPoint(x: 59.13, y: 51.05), CGPoint(x: 59.16, y: 51.6), CGPoint(x: 59.15, y: 52.15), CGPoint(x: 59.11, y: 52.71), CGPoint(x: 59.05, y: 53.26), CGPoint(x: 58.95, y: 53.81), CGPoint(x: 58.81, y: 54.36), CGPoint(x: 58.63, y: 54.92), CGPoint(x: 58.41, y: 55.47), CGPoint(x: 58.14, y: 56.02), CGPoint(x: 57.82, y: 56.57), CGPoint(x: 57.43, y: 57.11), CGPoint(x: 57.0, y: 57.63), CGPoint(x: 56.52, y: 58.11), CGPoint(x: 56.0, y: 58.55), CGPoint(x: 55.46, y: 58.94), CGPoint(x: 54.92, y: 59.27), CGPoint(x: 54.36, y: 59.54), CGPoint(x: 53.81, y: 59.75), CGPoint(x: 53.26, y: 59.92), CGPoint(x: 52.71, y: 60.04), CGPoint(x: 52.15, y: 60.13), CGPoint(x: 51.6, y: 60.17), CGPoint(x: 51.05, y: 60.17), CGPoint(x: 50.5, y: 60.14), CGPoint(x: 49.94, y: 60.06), CGPoint(x: 49.39, y: 59.95), CGPoint(x: 48.84, y: 59.79), CGPoint(x: 48.29, y: 59.58), CGPoint(x: 47.73, y: 59.31), CGPoint(x: 47.18, y: 58.99), CGPoint(x: 46.64, y: 58.61), CGPoint(x: 46.11, y: 58.19), CGPoint(x: 45.59, y: 57.71), CGPoint(x: 45.11, y: 57.21), CGPoint(x: 44.68, y: 56.68), CGPoint(x: 44.29, y: 56.13), CGPoint(x: 43.95, y: 55.58), CGPoint(x: 43.66, y: 55.03), CGPoint(x: 43.41, y: 54.48), CGPoint(x: 43.2, y: 53.92), CGPoint(x: 43.03, y: 53.37), CGPoint(x: 42.9, y: 52.82), CGPoint(x: 42.79, y: 52.27), CGPoint(x: 42.72, y: 51.71), CGPoint(x: 42.67, y: 51.16), CGPoint(x: 42.65, y: 50.61), CGPoint(x: 42.66, y: 50.06), CGPoint(x: 42.69, y: 49.5), CGPoint(x: 42.75, y: 48.95), CGPoint(x: 42.84, y: 48.4), CGPoint(x: 42.95, y: 47.85), CGPoint(x: 43.09, y: 47.29), CGPoint(x: 43.26, y: 46.74), CGPoint(x: 43.46, y: 46.19), CGPoint(x: 43.69, y: 45.64), CGPoint(x: 43.95, y: 45.08), CGPoint(x: 44.25, y: 44.53), CGPoint(x: 44.58, y: 43.98), CGPoint(x: 44.94, y: 43.43), CGPoint(x: 45.34, y: 42.87), CGPoint(x: 45.79, y: 42.33), CGPoint(x: 46.26, y: 41.79), CGPoint(x: 46.77, y: 41.26), CGPoint(x: 47.3, y: 40.76), CGPoint(x: 47.85, y: 40.29), CGPoint(x: 48.4, y: 39.86), CGPoint(x: 48.95, y: 39.46), CGPoint(x: 49.5, y: 39.1), CGPoint(x: 50.06, y: 38.77), CGPoint(x: 50.61, y: 38.48), CGPoint(x: 51.16, y: 38.21), CGPoint(x: 51.71, y: 37.96), CGPoint(x: 52.27, y: 37.74), CGPoint(x: 52.82, y: 37.54), CGPoint(x: 53.37, y: 37.38), CGPoint(x: 53.9, y: 37.26), CGPoint(x: 54.4, y: 37.22)],
    ]

    /// 酷我 K：左竖 + 右箭形两块，中间是心形缺口
    static let kuwoK: [[CGPoint]] = [
            [CGPoint(x: 63.9, y: 30.61), CGPoint(x: 61.1, y: 31.54), CGPoint(x: 59.0, y: 32.94), CGPoint(x: 43.57, y: 48.36), CGPoint(x: 42.41, y: 50.7), CGPoint(x: 42.17, y: 53.97), CGPoint(x: 43.34, y: 56.78), CGPoint(x: 59.0, y: 72.43), CGPoint(x: 60.63, y: 73.6), CGPoint(x: 63.43, y: 74.77), CGPoint(x: 67.17, y: 75.0), CGPoint(x: 69.98, y: 74.3), CGPoint(x: 72.08, y: 73.13), CGPoint(x: 74.88, y: 70.09), CGPoint(x: 76.05, y: 67.52), CGPoint(x: 76.29, y: 63.32), CGPoint(x: 75.58, y: 60.75), CGPoint(x: 72.78, y: 56.78), CGPoint(x: 68.81, y: 53.04), CGPoint(x: 68.81, y: 52.34), CGPoint(x: 73.71, y: 47.43), CGPoint(x: 75.12, y: 45.33), CGPoint(x: 76.05, y: 42.52), CGPoint(x: 76.05, y: 39.25), CGPoint(x: 75.12, y: 36.21), CGPoint(x: 72.31, y: 32.71), CGPoint(x: 68.57, y: 30.84)],
            [CGPoint(x: 35.63, y: 29.21), CGPoint(x: 32.36, y: 30.61), CGPoint(x: 29.56, y: 33.18), CGPoint(x: 28.15, y: 35.75), CGPoint(x: 27.69, y: 37.62), CGPoint(x: 27.69, y: 67.99), CGPoint(x: 29.09, y: 71.73), CGPoint(x: 31.43, y: 74.3), CGPoint(x: 35.16, y: 76.17), CGPoint(x: 39.14, y: 76.4), CGPoint(x: 41.71, y: 75.7), CGPoint(x: 44.04, y: 74.3), CGPoint(x: 46.61, y: 71.26), CGPoint(x: 47.55, y: 68.93), CGPoint(x: 47.78, y: 66.82), CGPoint(x: 40.3, y: 59.35), CGPoint(x: 39.14, y: 57.48), CGPoint(x: 38.2, y: 54.21), CGPoint(x: 38.2, y: 51.17), CGPoint(x: 38.67, y: 49.3), CGPoint(x: 40.07, y: 46.5), CGPoint(x: 47.78, y: 38.55), CGPoint(x: 47.78, y: 37.62), CGPoint(x: 46.14, y: 33.41), CGPoint(x: 43.57, y: 30.84), CGPoint(x: 39.84, y: 29.21)],
    ]

    /// 酷我左上角那颗音符
    static let kuwoNote: [[CGPoint]] = [
            [CGPoint(x: 21.38, y: 0.0), CGPoint(x: 18.11, y: 2.57), CGPoint(x: 16.0, y: 3.5), CGPoint(x: 13.67, y: 3.97), CGPoint(x: 11.8, y: 5.61), CGPoint(x: 11.33, y: 7.71), CGPoint(x: 12.03, y: 9.58), CGPoint(x: 19.04, y: 16.59), CGPoint(x: 19.74, y: 18.22), CGPoint(x: 19.28, y: 20.09), CGPoint(x: 16.47, y: 23.36), CGPoint(x: 15.54, y: 25.47), CGPoint(x: 15.54, y: 28.27), CGPoint(x: 16.0, y: 29.67), CGPoint(x: 16.94, y: 31.07), CGPoint(x: 18.34, y: 32.24), CGPoint(x: 20.68, y: 33.18), CGPoint(x: 22.78, y: 33.18), CGPoint(x: 25.12, y: 32.24), CGPoint(x: 27.22, y: 30.37), CGPoint(x: 28.86, y: 27.34), CGPoint(x: 29.09, y: 25.0), CGPoint(x: 28.62, y: 22.9), CGPoint(x: 27.45, y: 20.79), CGPoint(x: 18.11, y: 11.45), CGPoint(x: 18.11, y: 10.98), CGPoint(x: 18.81, y: 10.28), CGPoint(x: 19.98, y: 9.81), CGPoint(x: 21.61, y: 8.18), CGPoint(x: 22.78, y: 6.07), CGPoint(x: 23.01, y: 2.34), CGPoint(x: 22.31, y: 0.23)],
    ]
}

/// 平台标配色：只在深纸底上做「提亮版」，不用品牌原底色
private enum BrandColor {
    static let kuwoOrange = Color(red: 1.00, green: 0.478, blue: 0.200)
    static let kuwoBlue = Color(red: 0.161, green: 0.714, blue: 0.961)
    static let neteaseRed = Color(red: 1.00, green: 0.302, blue: 0.302)
}

/// 榜单页头部那块 96pt 平台标（形状同收藏页的方块卡：纸面 + 细边 + 居中图形）
struct ChartPlatformMark: View {

    enum Brand {
        case kuwo
        case netease
    }

    let brand: Brand
    var size: CGFloat = 96

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(Tokens.Palette.paperElevated)
            // 一层很淡的品牌色晕：不抄人家的红圆底/黄底，但两块并排时一眼能分开
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.02)],
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)

            mark
                // 图形占方块的 78%，四周留一圈呼吸位（和收藏页那块 96pt 卡的比例接近）
                .frame(width: size * 0.78, height: size * 0.78)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var tint: Color {
        switch brand {
        case .kuwo: return BrandColor.kuwoOrange
        case .netease: return BrandColor.neteaseRed
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch brand {
        case .kuwo:
            ZStack {
                BrandMarkRingShape()
                    .stroke(BrandColor.kuwoOrange,
                            lineWidth: BrandMark.kuwoRingThickness / 100 * size * 0.78)
                BrandMarkShape(polygons: BrandMark.kuwoK)
                    .fill(BrandColor.kuwoOrange)
                BrandMarkShape(polygons: BrandMark.kuwoNote)
                    .fill(BrandColor.kuwoBlue)
            }
        case .netease:
            BrandMarkShape(polygons: BrandMark.netease)
                .fill(BrandColor.neteaseRed, style: FillStyle(eoFill: true))
        }
    }
}

/// 把 0..100 的多边形画成平滑闭合曲线；`eoFill` 负责"一笔画"里的小孔
private struct BrandMarkShape: Shape {

    let polygons: [[CGPoint]]

    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        var path = Path()
        for poly in polygons where poly.count >= 3 {
            path.addCatmullRomClosed(poly.map { CGPoint(x: $0.x * s, y: $0.y * s) })
        }
        return path
    }
}

/// 酷我外圈（椭圆描边）
private struct BrandMarkRingShape: Shape {

    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        let cx = BrandMark.kuwoRingCX * s
        let cy = BrandMark.kuwoRingCY * s
        let rx = BrandMark.kuwoRingRX * s
        let ry = BrandMark.kuwoRingRY * s
        var path = Path()
        path.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
        return path
    }
}

private extension Path {

    /// 闭合多边形 → 经过所有顶点的平滑曲线（Catmull-Rom 转三次贝塞尔）。
    /// 矢量化出来的点是密集折线，直接用会看出棱角；这一层把它磨成一条顺的线。
    mutating func addCatmullRomClosed(_ pts: [CGPoint]) {
        guard pts.count >= 3 else { return }
        let n = pts.count
        move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n]
            let p1 = pts[i]
            let p2 = pts[(i + 1) % n]
            let p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            addCurve(to: p2, control1: c1, control2: c2)
        }
        closeSubpath()
    }
}

extension View {
    /// 让 `LazyVStack` 的 section header 吸顶时有一个干净的纸底（不带阴影，避免页内出现横条）
    func stickySectionBackground() -> some View {
        background(Tokens.Palette.paper)
    }

    /// 列表页的「定位到正在播放」：**一条修饰符接上**（导航栏按钮 + 失败轻提示）。
    ///
    /// 老板 2026-12-10：「定位这个功能也是一个全局功能，只要有榜单这个东西就应该有定位」。
    /// 以前只有 6 个页面各自手接（`SongLocator` + `LocateNowPlayingButton` + `.locateToast` 三行），
    /// 网易榜/网易歌单/B站榜漏了就一直没有。现在统一成这一条：调用方只需要
    ///   ① `@State private var locator = SongLocator()`
    ///   ② 列表挂 `.nowPlayingLocator(locator, current: player.currentSong, songs: visibleSongs, proxy: proxy)`
    ///   ③ 行上挂 `.locatedFlash(active: locator.isHighlighted(song))`
    func nowPlayingLocator(_ locator: SongLocator,
                           current: Song?,
                           songs: [Song],
                           proxy: ScrollViewProxy) -> some View {
        self
            .locateToast(locator.toast)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    LocateNowPlayingButton {
                        locator.locate(current: current, songs: songs, proxy: proxy)
                    }
                }
            }
    }
}

// MARK: - 歌曲列表页骨架（2026-12-10：老板要求把 9 页各自拼的部分合并成一套）
//
// 老板原话：「把刚才全局公用的 9 处你建议的合并，共同出一个包」。
//
// 合并之前，9 个页面各自重复写同一段壳：
//   `ScrollViewReader { List { Section { 行 } header: { SongListHeader(...) } } }`
//   + `.songListSurface()` + `.readableWidth()` + `.scrollIndicators(.hidden)`
//   + 右侧「定位」按钮 + 定位失败的轻提示 + 离开时清掉本页搜索词。
// 每一处漏一行，那个页面就少一个能力（这一轮网易榜/B站榜就是漏了「定位」）。
//
// 现在壳只在这里有一份：页面只提供「头部内容」和「行内容」，
// 容器、吸顶、纸底、定位、清搜索全部自动一致。
//
// 注意：这个壳是**不可见的管线**（容器/底色/定位/清搜索），不是头部模板——
// 头部长什么样由页面自己用上面的零件拼（见文件顶部 2026-12-10 的说明）。

struct SongCollectionScaffold<Content: View>: View {

    @Binding var search: ListSearchState
    let locator: SongLocator
    /// 定位要用的歌（按**屏幕上这一列**的顺序：筛选后就是筛选结果，和实际行号对得上）
    let locateSongs: [Song]
    /// 正在播放的那首（`player.currentSong`）
    let current: Song?
    /// 离开页面时清掉本页搜索词（与原来 7 个页面的 `.onDisappear { search.clear() }` 一致）
    var clearsSearchOnDisappear: Bool = true

    /// 容器样式。
    ///
    /// - `false`（默认，9 个歌曲列表页）：`List`。行是虚拟化的、Section 头天然吸顶，
    ///   几百上千行也只建看得见的那几行。
    /// - `true`（只有 B站榜）：`ScrollView + LazyVStack`。
    ///   原因只有一个：**B站榜要在热歌榜/二创榜之间做"整块滑进滑出"**（老板 2026-12-10 18:10：
    ///   "要上一版歌单广场的切换动画"）。`List` 会把滑出可视区的行当"离开可视区"回收 ——
    ///   实测整列偏移 460pt 时滑到一半整片行就没了（录屏里 0.15s 全黑）。
    ///   `LazyVStack` 里整块 `VStack` 的 `.transition(.move)` 是渲染层变换，不会触发回收。
    ///   B站榜一期只有 20–30 行，不需要 List 的虚拟化。
    var scrolls: Bool = false

    /// `List { ... }` 或 `LazyVStack { ... }` 里面的内容（Section 由页面自己写——各页的段结构不同）
    @ViewBuilder var list: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            container
                .songListSurface()
                .readableWidth()
                .scrollIndicators(.hidden)
                // 页面底色统一在这里上（2026-12-10：老板发现有的榜单页整页变纯黑、有的还是纸色，
                // 原因是各页自己挂 .background，迁移时漏掉哪个就黑一页）
                .background(Tokens.Palette.paper.ignoresSafeArea())
                .nowPlayingLocator(locator, current: current, songs: locateSongs, proxy: proxy)
        }
        .onDisappear {
            if clearsSearchOnDisappear { search.clear() }
        }
    }

    /// 两种容器只在这里分叉，上下所有修饰符（纸底 / 定位 / 清搜索）两边共用。
    @ViewBuilder
    private var container: some View {
        if scrolls {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    list()
                }
            }
        } else {
            List {
                list()
            }
        }
    }
}


/// 列表区里的"搜了但没命中"行（2026-11-27 真机 bug 的修法）
///
/// 只占列表区域，**不动头部**——搜索框常驻，用户可以改词，也可以点「清除搜索」回到全量。
struct ListNoMatchRow: View {

    let query: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("没有匹配「\(query.trimmingCharacters(in: .whitespacesAndNewlines))」的歌")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Haptics.trackChange()
                onClear()
            } label: {
                Text("清除搜索")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: 34)
                    .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.12)))
                    .foregroundStyle(Tokens.Palette.vermilion)
            }
            .buttonStyle(.press)
            .accessibilityHint("清空搜索词，恢复整页列表")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.xl)
        .accessibilityElement(children: .contain)
    }
}

import SwiftUI
import UIKit

// MARK: - 全局组件（设计稿 §2）

// MARK: 纸底

extension View {
    /// 所有页面根视图都套这一层（设计稿 §2 / §5.3）
    func paperBackground() -> some View {
        background(Tokens.Palette.paper.ignoresSafeArea())
    }
}

// MARK: 封面

/// 歌曲封面：原图 → 加载失败/缺失时用 CoverResolver 兜底 → 仍无则占位
struct SongArtwork: View {
    let song: Song
    var size: CGFloat = Tokens.Size.songRowArtwork
    var radius: CGFloat = Tokens.Radius.artworkSmall

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: coverKey) { await load() }
    }

    /// 封面指纹：**只有这串变了才重新取图**（`song.id` 不变，但图可能换了）。
    ///
    /// 第 44 轮起这里只有 `id#coverRevision`，但真正换图的路径一个都不 +1 代次：
    ///   · `MetadataMatcher.merge` 用联网匹配的 picURL 覆盖 `song.picURL`；
    ///   · 补料把图写进 `Cover/<基名>.jpg`（`markDirectoryCacheDirty()` 只重建行状态表）。
    /// 于是 `ForEach` 里的老行（identity 不变）`.task` 从不重跑，`@State image` 一直是 nil
    /// ——老板 2026-11-21 录屏里"编辑页明明有封面、保存后那一行还是音符占位"就是这条。
    /// 编辑页是新视图，`.task` 会跑一次，所以只有它显示正常。
    /// 现在把「封面地址 + 本地旁车封面路径 + 代次」一起算进指纹，三个来源任一变化都会重取。
    private var coverKey: String {
        let local = DownloadManager.shared.rowFacts[song.id]?.coverPath ?? ""
        return "\(song.id)#\(song.coverRevision)#\(song.picURL ?? "-")#\(local)"
    }

    /// 封面走内存缓存：滚动离开再回来不重新下载（AsyncImage 会重下）
    ///
    /// r65：取图逻辑收进 `CoverImageCache.image(for:)`，播放页也走同一条链
    /// ——老板反馈"列表里有封面、点进播放页却没有封面"，根因就是播放页只读 `song.picURL`，
    /// 没有走这条路（网易/酷我的歌常常 picURL 为空，靠 CoverResolver 兜底才有图）。
    ///
    /// 第二十轮（老板：半壶纱播完、切到奢香夫人时**悬浮栏封面不换**）：这里原来第一行是
    /// `if image != nil { return }`。`.task(id: song.id)` 虽然会随换歌重跑，但函数一进门就返回，
    /// 于是 `@State image` 一直留着上一首那张图 —— 列表行因为随列表重建看不出问题，
    /// 悬浮栏是常驻视图，一眼就能看出"封面没换"。
    /// 现在**每次 id 变都取一次**：取图期间旧图先留着（不闪占位），取到再替换；
    /// 中途又被换歌时 `.task` 会取消旧任务，这里用 `Task.isCancelled` 挡住过期结果覆盖新图。
    private func load() async {
        // t4（第 41 轮打点）：列表每一行都会走这里，计数用于判断"一屏到底建了多少行"
        PerfProbe.noteArtwork()
        // 已下载 / 导入的歌：先试本地旁车封面（离线也有图，不等网络）
        // 第 41 轮 P0-3 起 `localCoverURL` 只读内存里的行状态表，不再逐行 stat/列目录
        if let local = DownloadManager.shared.localCoverURL(for: song),
           let img = await CoverImageCache.shared.image(forFile: local) {
            guard !Task.isCancelled else { return }
            image = img
            return
        }
        let loaded = await CoverImageCache.shared.image(for: song)
        guard !Task.isCancelled else { return }
        image = loaded
    }

    private var placeholder: some View {
        ZStack {
            Tokens.Palette.paperElevated
            Image(systemName: "music.note")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: SongRow（§2.1）

/// 全 App 唯一行样式：52 封面 + 歌名 + 歌手·专辑 + 平台胶囊 + 时长
///
/// r65（老板反馈 ⑧："每一条返回结果都太细了，显得挨的很紧，可以查看图片中的样式"）：
/// 参照群里那张截屏的排布——封面 48→52、行内上下各留 12（行高 ≈ 76）、标题与副行间距 3、
/// 列表**不再用分隔线**，靠行高本身隔开；按压时整行铺一层高亮（见 `.rowPress`）。
struct SongRow: View {
    let song: Song
    var showsFavorite = false
    var isFavorite = false
    var onFavorite: (() -> Void)?
    var subtitle: String?
    /// 行尾的「原唱 / 翻唱」小标签（2026-12-01）。nil = 不占位。
    /// 由调用方决定给不给（目前只有搜索页传，其余 12 处复用这一行的页面观感不变）。
    var badge: String? = nil
    /// 榜单/歌单页要的名次位（1 开始）。传 nil 就不占位。
    /// 第二十轮（老板："榜单页太丑、太细了"）：榜单页改回用这个统一行样式，
    /// 名次作为行首的小字——不再另写一套更瘦的榜单行。
    var leadingRank: Int?
    /// 多选态：nil = 不在多选（不占位）；true/false = 显示勾选圈并给状态
    /// （2026-11-21 老板："下载 tab 加多选，支持全选和批量删除"）
    var isSelected: Bool? = nil

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(isSelected ? Tokens.Palette.vermilion : Color.secondary.opacity(0.5))
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
            if let leadingRank {
                // 第二十轮（老板 r83：榜单最后一行"100"横向挤不下、被折成了两行）：
                // 名次槽 20 → 26，并且 `lineLimit(1)` + `minimumScaleFactor` 双保险——
                // 20pt 刚好够两位数，三位数（100）就会换行；大字号下再缩一点也比折行好看。
                Text(String(format: "%02d", leadingRank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(leadingRank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)
            }

            SongArtwork(song: song)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(song.name)
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .layoutPriority(1)
                    if let badge {
                        OriginalBadge(text: badge)
                    }
                }
                Text(subtitle ?? secondaryText)
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Tokens.Spacing.xs)

            // r66（老板反馈 ③"后面的标签统一都被挤压了，要横着显示"）：
            // 歌名/专辑一长，HStack 就把右边这组挤扁 —— 平台胶囊被压成一字一行、
            // 时长 "03:43" 折成 "03:4 / 3"。这一组给 `fixedSize` + 最高布局优先级，
            // 宁可让左边的歌名省略号，也不让标签换行。
            HStack(spacing: Tokens.Spacing.xs) {
                PlatformChip(platform: song.platform)
                Text(song.durationText)
                    .font(FontRole.metadata)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .frame(minWidth: 36, alignment: .trailing)
                if showsFavorite, let onFavorite {
                    Button(action: onFavorite) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(isFavorite ? Tokens.Palette.vermilion : Color.secondary)
                            .minimumTapTarget()
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(isFavorite ? "取消收藏" : "收藏")
                }
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        // 行高用 minHeight 而不是 height：Dynamic Type 最大档（AX5）时行要能长高，不能截断
        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.vertical, Tokens.Spacing.xxs)
        .padding(.horizontal, Tokens.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(song.name)，\(badge.map { "\($0)，" } ?? "")\(song.singer)，\(song.durationText)")
        .accessibilityHint(isSelected == nil ? "轻点播放" : (isSelected == true ? "轻点取消选择" : "轻点选择"))
    }

    private var secondaryText: String {
        song.album.isEmpty ? song.singer : "\(song.singer) · \(song.album)"
    }
}

/// 搜索结果行上的「原唱 / 翻唱」小标签（2026-12-01）
///
/// 只由 `SongRow.badge` 决定显示，别处不传就不出现——所以复用 `SongRow` 的十几个页面
/// （榜单 / 歌单 / 收藏 / 识曲历史…）观感一个像素都不变。
private struct OriginalBadge: View {
    let text: String

    private var isOriginal: Bool { text == "原唱" }

    private var tint: Color {
        isOriginal ? Tokens.Palette.vermilion : Color.secondary
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

/// 平台胶囊（§3.3）：统一墨色胶囊 + 文字，不用四家各自的颜色
///
/// r66：胶囊里的文字**必须单行且不压缩**——搜索结果是两字平台名（酷狗/酷我），
/// 被挤窄以后会变成一字一行（老板截屏里就是竖着排的）。
struct PlatformChip: View {
    let platform: MusicPlatform

    var body: some View {
        Text(platform.shortName)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(Color.primary.opacity(0.05))
            )
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
            .foregroundStyle(.secondary)
    }
}

// MARK: StatusLine（§2.2）

/// 状态行：进行中 / 换源 / 错误 / 提示，一律"图标 + 文字"，不靠颜色单独传达
struct StatusLine: View {
    enum Kind {
        case progress(String)
        case switching(String)
        case error(String)
        case info(String)
    }

    let kind: Kind

    var body: some View {
        HStack(spacing: 6) {
            switch kind {
            case .progress(let text):
                ProgressView().scaleEffect(0.6)
                body(text, color: .secondary)
            case .switching(let text):
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                body(text, color: .secondary)
            case .error(let text):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                body(text, color: .orange)
            case .info(let text):
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                body(text, color: .secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 18)
        .accessibilityElement(children: .combine)
    }

    private func body(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

// MARK: 平台状态行（§2.5）

/// 搜索结果顶部：`酷我 12 · QQ 8 · 网易 暂无 · 酷狗 5`，失败显示"超时"
struct PlatformStatusRow: View {
    let results: [SearchService.PlatformResult]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Text(" · ")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                HStack(spacing: 3) {
                    Text(item.platform.shortName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(item.failed || item.songs.isEmpty ? Color.secondary : Color.primary)
                    if item.failed {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.orange)
                        Text("超时")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if item.songs.isEmpty {
                        Text("暂无")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text("\(item.songs.count)")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var ordered: [SearchService.PlatformResult] {
        results
    }

    private var accessibilityText: String {
        ordered.map { item in
            if item.failed { return "\(item.platform.shortName)超时" }
            if item.songs.isEmpty { return "\(item.platform.shortName)无结果" }
            return "\(item.platform.shortName)\(item.songs.count)条"
        }.joined(separator: "，")
    }
}

// MARK: MediaCard（§2.4）

/// 横向卡片：160pt 方图 + 标题 + 副标题（发现页的编辑精选 / 最近播放）
struct MediaCard: View {
    let title: String
    let subtitle: String
    var artwork: AnyView? = nil      // 没有封面图时用纯色块
    var size: CGFloat = 160
    var onTap: (() -> Void)?

    var body: some View {
        // 第三十二轮：从 `onTapGesture` 改成 Button + `.pressSubtle`——
        // 大卡片原来点下去只有导航，没有任何"被按住"的画面，老板对着 Light Player 说"反馈不明显"。
        Button {
            onTap?()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let artwork {
                        artwork
                    } else {
                        ZStack {
                            Tokens.Palette.paperElevated
                            Image(systemName: "music.note")
                                .font(.title3)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.top, Tokens.Spacing.xs)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(width: size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressSubtle)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: 状态页（空 / 加载 / 失败）

struct EmptyStateView: View {
    let title: String
    let systemImage: String
    var description: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let description {
                Text(description)
            }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
            }
        }
    }
}

/// 首屏骨架：几行灰块，比整屏转圈更少跳动
struct SkeletonRows: View {
    var count = 5

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: Tokens.Spacing.s) {
                    RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: Tokens.Size.songRowArtwork, height: Tokens.Size.songRowArtwork)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.08))
                            .frame(height: 12).frame(maxWidth: 160, alignment: .leading)
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.05))
                            .frame(height: 10).frame(maxWidth: 110, alignment: .leading)
                    }
                    Spacer()
                }
                .frame(height: Tokens.Size.songRowHeight)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: 轻提示（Toast）

/// 一句话、1.4 秒自动消失、不吃点击的轻提示。
///
/// 老板 r86："所有模块点击「换一批」之后需要有个小弹窗提醒，否则用户根本不知道有没有更新。"
/// 不做系统 Alert（会打断操作、要点确定），也不做卡片（太重），就是迷你条上方浮一条胶囊。
struct ToastView: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Tokens.Palette.paper)
            .padding(.horizontal, Tokens.Spacing.m)
            .padding(.vertical, Tokens.Spacing.xs)
            .background(Capsule().fill(Color.primary.opacity(0.86)))
            .padding(.bottom, Tokens.Size.miniPlayerHeight + Tokens.Spacing.m)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: 小工具

/// 区块标题（发现/资料库用）：标题 + 右侧可点动作
struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(FontRole.sectionTitle)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.footnote)
                    .foregroundStyle(Tokens.Palette.vermilion)
                    .lineLimit(1)
                    // 老板 2026-11-24：按钮文案不许被左边的标题挤成"…"，宽度按内容取
                    .fixedSize(horizontal: true, vertical: false)
                    .buttonStyle(.press)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }
}

/// 待接入占位：明确写出"这一块随哪一期接入"，不用假数据糊
struct PendingFeatureRow: View {
    let title: String
    let note: String

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "clock.badge.questionmark")
                .foregroundStyle(.tertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(FontRole.songTitle)
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(FontRole.metadata)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 全 App 统一按压反馈（2026-12-07：只保留短按）
//
// 老板（第六十二轮）："长按根本没有什么作用，做这个前端动画显示也就没什么必要，
// 所以可以只保留短按的动画，长按的取消掉即可，全局生效，全局只有短按反馈动画即可。"
// 于是这里只剩两件事：普通按钮「缩小 + 压暗」，列表行「一整条亮带从中间铺开」。
// 长按的亮区、门槛、生长曲线、松手分档**全部删除**——按压多久都是同一段动画。

/// 普通按钮：按下缩到 0.95、压暗到 0.78，松手用慢一档 spring 回弹。
/// 列表行：**单层**亮带，高度一直是整行，只从中间向左右铺开（52% → 100%，0.16s）。
///
/// 视觉参数来自 12-04 的 Light Player 参考逐帧实测：
/// 高亮是一块**同一个灰度**的直角亮带（18%），没有"底 + 核心"两层，也没有中心热斑；
/// 高度从第一帧就是整行，宽度同时向左右两边长。
/// 之前的"底层 18% + 径向核心 15%（scaleEffect 双向放大）"会被看成
/// "先亮一块、再向上下扩散"，和 LP 不是一回事，已整段删除。
///
/// 也不使用每行 `DragGesture` / `GeometryReader` / RippleFill：
/// 那些每行手势会抢搜索/列表滚动（搜索偶尔不触发）、长列表也会卡。
/// 快速点按的投递靠 0×0 的 `ScrollTouchFix`，但**只挂行**，不挂搜索框/工具栏，
/// 所以不会再出现"点搜索没反应"；**有左滑的列表不挂**（会弄死 swipeActions）。
struct PressFeedbackButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    var dim: Double = 0.78

    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: scale, dim: dim, isRow: false) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == PressFeedbackButtonStyle {
    /// 用法：`.buttonStyle(.press)`
    static var press: PressFeedbackButtonStyle { PressFeedbackButtonStyle() }
    /// 大块卡片用更轻的缩放（整张卡缩 0.95 会显得晃）
    static var pressSubtle: PressFeedbackButtonStyle {
        PressFeedbackButtonStyle(scale: 0.985, dim: 0.92)
    }
}

/// **已退役（第六十四轮）**：列表行统一改成 .plain + 行动作回放（RowTapFlash），
/// 这个样式已经没有调用点。留着只为不碰按钮那条路（PressFeedbackSurface 的 isRow 分支），
/// 谁要再用它，先看 check_ui_hygiene.py 的 R5 —— 它会直接让 CI 变红：
/// 手指一落下就亮，在可滚动列表里**上下滑动也会闪**，而且会关掉 delaysContentTouches 把左滑弄死。
struct RowPressButtonStyle: ButtonStyle {
    /// 保留旧参数只为不破坏调用点；新的单层亮带用固定 LP 值。
    var highlight: Double = 0.30
    var cornerRadius: CGFloat = 0
    var handsOffToPage: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: 1, dim: 1, isRow: true) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == RowPressButtonStyle {
    /// 用法（列表行）：`Button { … } label: { SongRow(song: song) }.buttonStyle(.rowPress)`
    static var rowPress: RowPressButtonStyle { RowPressButtonStyle() }
    /// 用法（点歌条）：与 `.rowPress` 同一套；播放页延迟由 `RowTap` 负责。
    static var rowPressToPage: RowPressButtonStyle { RowPressButtonStyle() }
}

/// 按压态的唯一渲染层：把 `isPressed` 变成 LP 的单层横向亮带（行）或缩/压暗（按钮）。
///
/// 第六十二轮（2026-12-07，老板："长按根本没有什么作用，做这个前端动画显示也就没什么必要，
/// 所以可以只保留短按的动画，长按的取消掉即可，全局生效，全局只有短按反馈动画即可"）：
/// **长按那一整套整段删除** —— 0.30s 门槛、33% 亮区、0.80s 生长、松手 0.30s 淡出、
/// 以及配套的计时任务与状态。现在每一次按压只有一件事：
/// 亮带从 52% 宽铺满整行（0.16s）、亮度 0.10s 到 18%，松手 0.17s 淡掉。
/// 行里只剩**一层普通矩形**（连自定义 `Shape` 都没有了），对 `List` 的左滑干扰最小。
private struct PressFeedbackSurface<Content: View>: View {
    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    let isRow: Bool
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// 行亮带的宽度进度（0 = 52% 宽，1 = 整行）；按钮不用。
    @State private var washProgress: Double = 0
    /// 行亮带的亮度；按钮不用。
    @State private var washAlpha: Double = 0
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?
    @State private var expandTask: Task<Void, Never>?

    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.content = content()
    }

    var body: some View {
        content
            .background {
                if isRow { rowWash }
            }
            .scaleEffect(!isRow && !reduceMotion && shown ? scale : 1)
            .opacity(!isRow && shown ? (reduceMotion ? min(dim, 0.7) : dim) : 1)
            // 只给行：关掉所在 UIScrollView/List 的 delaysContentTouches。
            // 搜索框/工具栏不挂，避免"点搜索没反应"。
            // 有左滑的列表**不用这个样式**（下载页的行用 `.plain` + 行动作回放），
            // 因为关了触摸犹豫，`swipeActions` 就再也拖不动。
            .background {
                if isRow {
                    ScrollTouchFix().frame(width: 1, height: 1)
                }
            }
            .onAppear {
                if isPressed {
                    if isRow {
                        washProgress = 1
                        washAlpha = PressTiming.washAlphaTap
                    } else {
                        shown = true
                    }
                }
            }
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if isRow {
                    handleRowPress(pressed)
                } else if pressed {
                    pressedAt = Date()
                    withAnimation(Tokens.Motion.pressDown) { shown = true }
                } else {
                    let elapsed = Date().timeIntervalSince(pressedAt)
                    let remain = max(0, PressTiming.minVisible - elapsed)
                    releaseTask = Task { @MainActor in
                        if remain > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(remain * 1_000_000_000))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation(Tokens.Motion.pressUp) { shown = false }
                    }
                }
            }
    }

    /// 行：亮带从中间铺开（52% → 100%），松手淡出。**只有这一层，不再区分短按/长按。**
    ///
    /// 第五十六轮（老板："肉眼上看起码不是圆角；动画略显死板"）两条修正：
    /// ① 亮带是**直角**；② 宽度和亮度**分开走曲线**：宽度 easeInOut 慢起步，
    /// 亮度 0.10s 先到位。同一条 easeOut 会把两者绑死，看起来就是"一块板被拉出来"。
    private func handleRowPress(_ pressed: Bool) {
        if pressed {
            pressedAt = Date()
            expandTask?.cancel()

            // 先把亮带摆回起手宽度：这一下不带动画、alpha 又是 0，看不见。
            // 等这一帧画出来再开始铺开——否则下一次按压会"整行直接闪出来"。
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                washProgress = 0
                washAlpha = 0
            }

            expandTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled else { return }
                // 宽度和亮度必须**分两拍**提交：同一个 runloop 里的两次 withAnimation
                // 会被合并成一条曲线，那就又回到"板和光一起动"的死板感了。
                withAnimation(.easeInOut(duration: PressTiming.washExpand)) {
                    washProgress = 1
                }
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                        washAlpha = PressTiming.washAlphaTap
                    }
                }
            }
            return
        }

        // 松手：铺开没走完的先补上，再淡掉。
        let elapsed = Date().timeIntervalSince(pressedAt)
        let wait = max(0, PressTiming.washSettled - elapsed)
        releaseTask = Task { @MainActor in
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.easeOut(duration: PressTiming.tapFade)) {
                washAlpha = 0
            }
        }
    }

    @ViewBuilder private var rowWash: some View {
        // 直角亮带：高度一直是整行，只有宽度在变（所以不会"向上下扩散"）。
        // 用 `scaleEffect(x:)` 而不是自定义 Shape：不改布局、不建路径，
        // 行里就只剩一层最普通的矩形。
        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: reduceMotion
                            ? 1
                            : PressTiming.washStartWidth
                                + (1 - PressTiming.washStartWidth) * washProgress,
                         y: 1,
                         anchor: .center)
            .opacity(washAlpha)
            .allowsHitTesting(false)
    }
}

/// 0×0 探针：只给列表行用，找到自己所在的 `UIScrollView`，把 `delaysContentTouches` 关掉。
/// 只解决“快速点按时 isPressed 来不及渲染”，不碰滚动/手势识别，也不挂 DragGesture。
///
/// **但它会弄死左滑**（2026-12-07 第六十二轮实测）：`delaysContentTouches = true` 是系统
/// "先犹豫一下再决定你是拖行还是点行内控件"的依据；关掉以后手指的横拖会被行里的按钮先接住，
/// `List` 的 `.swipeActions` 就再也不触发——真机表现是"行压根拖不动"。
/// 证据：v2.4.171 把这行删掉（注释写着"不再关 delaysContentTouches"）时左滑正常；
/// v2.4.174 只加了这一个探针，下载 tab 左滑从那一版起就拖不动了。
/// 所以有左滑的列表（下载页）**不用这个样式**：那几行用 `.plain` + 行动作触发的
/// 亮带回放（`TapFlashBand`），既保留系统的触摸犹豫（左滑能拖），又有一次看得见的反馈。
/// 一次"短按"亮带回放 —— 给**拿不到实时 `isPressed`** 的行用（下载页那几行）。
///
/// 为什么需要它：那几行所在的 List 必须保留 `delaysContentTouches`（否则左滑拖不动），
/// 代价是 `isPressed` 在快速点按时根本来不及渲染 —— 老板看到的"点了没反馈"。
/// 所以改成**行动作触发**：点下去（Button action 执行）那一刻把同一段亮带回放一次：
/// 52% → 100%（0.16s）+ 0.10s 到 18%，再 0.17s 淡掉。和别的列表是同一套参数。
struct TapFlashBand: View {

    @State private var progress: CGFloat = 0
    @State private var alpha: Double = 0

    var body: some View {
        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: CGFloat(PressTiming.washStartWidth)
                            + (1 - CGFloat(PressTiming.washStartWidth)) * progress,
                         y: 1, anchor: .center)
            .opacity(alpha)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeInOut(duration: PressTiming.washExpand)) { progress = 1 }
                withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                    alpha = PressTiming.washAlphaTap
                }
                withAnimation(.easeOut(duration: PressTiming.tapFade)
                                .delay(PressTiming.washExpand + 0.04)) { alpha = 0 }
            }
    }
}

/// 全局"刚点过哪一行"。**所有列表行共用这一套短按反馈**：
/// 手指落下**不亮**（所以上下滑动不会误触发亮带），点成功那一下才回放亮带。
///
/// 为什么不用 `isPressed`：列表要能滚动就得保留系统的触摸犹豫（`delaysContentTouches`），
/// 而这个犹豫会让 `isPressed` 来得太晚 —— 快速点按看不到，滑动却能看到（更糟）。
/// 改成"动作触发"两件事一起解决：滚动绝不误闪，点按一定看得见。
///
/// 用法：行动作里先 `RowTapFlash.shared.flash(id)`，行上加 `.tapFlashRow(id)`。
final class RowTapFlash: ObservableObject {

    static let shared = RowTapFlash()

    /// 正在回放的那一行（nil = 没有）
    @Published private(set) var rowID: String?
    /// 每次点按 +1：同一行连点也能重新播放动画
    @Published private(set) var token = 0
    /// 最后一次请求的序号，用来丢弃过期的清除任务
    private var latest = 0

    private init() {}

    func flash(_ id: String) {
        token &+= 1
        latest = token
        rowID = id
        let stamp = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { [weak self] in
            guard let self, self.latest == stamp else { return }
            self.rowID = nil
        }
    }
}

private struct TapFlashRowModifier: ViewModifier {

    let id: String

    @ObservedObject private var flash = RowTapFlash.shared

    func body(content: Content) -> some View {
        content.background {
            if flash.rowID == id {
                TapFlashBand().id(flash.token)
            }
        }
    }
}

extension View {
    /// 行背景的短按回放（配合 `RowTapFlash.shared.flash(id)`）
    func tapFlashRow(_ id: String) -> some View {
        modifier(TapFlashRowModifier(id: id))
    }
}

private struct ScrollTouchFix: UIViewRepresentable {

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DispatchQueue.main.async { apply(from: view) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        apply(from: uiView)
    }

    private func apply(from view: UIView) {
        var node = view.superview
        while let current = node {
            if let scroll = current as? UIScrollView {
                if scroll.delaysContentTouches { scroll.delaysContentTouches = false }
                return
            }
            node = current.superview
        }
    }
}


// MARK: - 滑动分段开关（2026-12-07 第六十六轮）

/// 两个（或几个）互斥的**视图模式**之间切换。
///
/// 为什么不用一排胶囊按钮：HIG 里"模式切换"是 segmented control —— 它是**一个控件**，
/// 有轨道、有一块跟着手指走的滑块；而「热门 / 最新」那种胶囊是"筛选"。
/// 两类控件长得一模一样地并排，会被读成同一类东西（老板："网易 酷我 这按钮太丑了，
/// 可以做成 酷我 | 网易 这样滑动的 UI 切换模式吗，羽化一下边缘，柔化一下切换动画"）。
///
/// 视觉：胶囊轨道 + **两端羽化**的描边（描边渐变到透明，不画满一圈硬线）；
/// 滑块是浅色胶囊，带一点同色柔光；切换用一条软弹簧（`spring(response: 0.36, dampingFraction: 0.87)`），
/// 减弱动效时退化成纯淡入。选中态换色同时带动画，文字不会"啪"地跳。
struct SlidingSegmentedControl<Option: Hashable>: View {

    let options: [Option]
    let title: (Option) -> String
    @Binding var selection: Option
    /// 每个分段的宽度（pt）
    var segmentWidth: CGFloat = 58

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 轨道高度（与 `FilterPill` 的 32pt 对齐，视觉上同一档）
    private let height: CGFloat = 32
    /// 滑块四周留 2pt，避免和轨道边线贴死
    private let inset: CGFloat = 2

    private var totalWidth: CGFloat { CGFloat(options.count) * segmentWidth }

    private var switchAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15)
                     : .spring(response: 0.36, dampingFraction: 0.87)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            // 轨道
            Capsule(style: .continuous)
                .fill(Tokens.Palette.paperElevated)

            // 描边：中间一段淡白，两头渐变到透明 —— 边缘是"羽化"的，不是一圈硬线
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(stops: [
                        .init(color: Color.primary.opacity(0), location: 0),
                        .init(color: Color.primary.opacity(0.10), location: 0.22),
                        .init(color: Color.primary.opacity(0.10), location: 0.78),
                        .init(color: Color.primary.opacity(0), location: 1)
                    ], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 0.5
                )

            // 滑块
            if let index = options.firstIndex(of: selection) {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(colors: [Color.primary.opacity(0.94),
                                                Color.primary.opacity(0.86)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: segmentWidth - inset * 2, height: height - inset * 2)
                    .shadow(color: Color.primary.opacity(reduceMotion ? 0 : 0.16),
                            radius: 7, y: 1)
                    .offset(x: inset + CGFloat(index) * segmentWidth)
                    .animation(switchAnimation, value: selection)
            }

            // 文字
            HStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    let selected = option == selection
                    Button {
                        guard !selected else { return }
                        Haptics.tabChanged()
                        withAnimation(switchAnimation) { selection = option }
                    } label: {
                        Text(title(option))
                            .font(.footnote.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Tokens.Palette.paper : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: segmentWidth, height: height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
                }
            }
        }
        .frame(width: totalWidth, height: height)
        .accessibilityElement(children: .contain)
    }
}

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

// MARK: - 全 App 统一按压反馈（2026-12-06：LP 体感 + 全局 + 无每行手势）

/// 普通按钮：按下缩到 0.95、压暗到 0.78，松手用慢一档 spring 回弹。
/// 列表行：**单层**亮带，高度一直是整行，只从中间向左右铺开（52% → 100%，0.15s）。
///
/// 视觉参数来自 12-04 的 Light Player 参考逐帧实测（2026-12-06 复量）：
/// 高亮是一块**同一个灰度**的圆角亮带（短按 18%，按住后 31%），没有"底 + 核心"两层，
/// 也没有中心热斑；高度从第一帧就是整行，宽度同时向左右两边长。
/// 之前的"底层 18% + 径向核心 15%（scaleEffect 双向放大）"会被看成
/// "先亮一块、再向上下扩散"，和 LP 不是一回事，已整段删除。
///
/// 但不再使用旧实现的每行 `DragGesture` / `GeometryReader` / RippleFill：
/// 那些每行手势会抢搜索/列表滚动（搜索偶尔不触发）、长列表也会卡。
/// 快速点按的投递仍靠 0×0 的 `ScrollTouchFix`，但**只挂行**，不挂搜索框/工具栏，
/// 所以不会再出现“点搜索没反应”。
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

struct RowPressButtonStyle: ButtonStyle {
    /// 保留旧参数只为不破坏调用点；新的单层亮带用固定 LP 值。
    var highlight: Double = 0.30
    var cornerRadius: CGFloat = 0
    var handsOffToPage: Bool = false
    /// 这一行所在的列表有没有 `swipeActions`。
    /// **有左滑的列表必须保持系统的触摸犹豫**，否则行根本拖不动（见 `ScrollTouchFix` 的注释）。
    /// 目前只有下载页的「已下载」列表挂了左滑。
    var keepsSystemTouchDelay: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: 1, dim: 1, isRow: true,
                             snappyTouch: !keepsSystemTouchDelay) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == RowPressButtonStyle {
    /// 用法（列表行）：`Button { … } label: { SongRow(song: song) }.buttonStyle(.rowPress)`
    static var rowPress: RowPressButtonStyle { RowPressButtonStyle() }
    /// 用法（点歌条）：与 `.rowPress` 同一套；播放页延迟由 `RowTap` 负责。
    static var rowPressToPage: RowPressButtonStyle { RowPressButtonStyle() }
    /// 用法（**有左滑的列表行**，目前只有下载页）：保留 `delaysContentTouches`，
    /// 否则横向拖拽会被行里的按钮吃掉，`.swipeActions` 永远不触发。
    static var rowPressSwipeable: RowPressButtonStyle {
        RowPressButtonStyle(keepsSystemTouchDelay: true)
    }
}

/// 按压态的唯一渲染层：把 `isPressed` 变成 LP 的单层横向亮带（行）或缩/压暗（按钮）。
private struct PressFeedbackSurface<Content: View>: View {
    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    let isRow: Bool
    /// 要不要关掉所在 `UIScrollView` 的 `delaysContentTouches`。
    /// **有左滑的列表必须为 false**：关掉"触摸犹豫"后，横向拖拽会被行里的按钮先接住，
    /// List 的行就再也拖不动了（v2.4.174 加回来 → 下载 tab 左滑从此失效）。
    let snappyTouch: Bool
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// 底色亮带的铺开进度（0 = 52% 宽，1 = 整行宽）；按钮不用。
    @State private var washProgress: Double = 0
    /// 行亮带的亮度（0 / 0.18）；按钮不用。
    @State private var washAlpha: Double = 0
    /// 长按「亮区」的铺开进度（0 = 33% 宽，1 = 整行宽）；短按一直是 0。
    @State private var fillProgress: Double = 0
    /// 长按亮区是否已经登场（LP 是"啪"一下出现 33% 宽，再从那里长）。
    @State private var fillShown = false
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?
    @State private var expandTask: Task<Void, Never>?
    @State private var fillTask: Task<Void, Never>?

    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         snappyTouch: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.snappyTouch = snappyTouch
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
            // 搜索框/工具栏不挂，避免“点搜索没反应”。
            // **有左滑的列表不挂**（`snappyTouch == false`）：见 `RowPressButtonStyle.keepsSystemTouchDelay`。
            .background {
                if isRow && snappyTouch {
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

    /// 行：底色亮带从中间铺开（52% → 100%），松手淡出。
    /// 短按：0.16s 铺满 18% 白，松手 0.17s 淡掉。**只有这一层**。
    /// 长按：按住 0.30s（`washFillStart`，短/长按的分界）之后，亮区才以 33% 宽出现，
    /// 再花 0.80s 长满整行（叠上底色合共 37%）；松手 0.30s 淡掉。
    ///
    /// 第六十一轮：亮区起点 0.08 → **0.30s**。0.08s 那套是照 LP 的"按下 0.10s 就有亮区"量的，
    /// 但 LP 那一下是它自己的长按手势；我们按下就铺，于是**每次轻点都会把长按亮区放出来**
    /// （老板："明明是短按判定为长按"）。生长曲线（0.80s / easeInOut）一个数没动。
    ///
    /// 第五十六轮（老板："肉眼上看起码不是圆角；动画略显死板"）两条修正：
    /// ① 亮带是**直角**（LP 慢速铺开时前缘几乎竖直：68px 高度只差 5px）；
    /// ② 宽度和亮度**分开走曲线**：宽度 easeInOut 慢起步（LP 首帧 53%、第 3 帧才 89%），
    ///    亮度 0.10s 先到位（LP 首帧就已经 69%）。同一条 easeOut 会把两者绑死，
    ///    看起来就是"一块板被拉出来"，不像"光铺开"。
    ///
    /// 第五十七轮（老板："短按已经可以了，长按还没优化好；短按就是长按加速"）：
    /// 长按不再"原地跳到 31%"，而是亮区持续长大；短按天然就是这套动画的前半段。
    private func handleRowPress(_ pressed: Bool) {
        if pressed {
            pressedAt = Date()
            expandTask?.cancel()
            fillTask?.cancel()

            // 先把亮带摆回起手宽度：这一下不带动画、alpha 又是 0，看不见。
            // 等这一帧画出来再开始铺开——否则下一次按压会“整行直接闪出来”。
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                washProgress = 0
                washAlpha = 0
                fillProgress = 0
                fillShown = false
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
            // 按住：按下 0.30s（长按门槛）后亮区"啪"一下以 33% 宽出现在手指那一带，再持续长大。
            // 0.30s 之内松手 = 纯短按，亮区根本不会登场。
            fillTask = Task { @MainActor in
                let delay = 0.016 + PressTiming.washFillStart
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !Task.isCancelled else { return }
                fillShown = true
                withAnimation(.easeInOut(duration: PressTiming.washFill)) {
                    fillProgress = 1
                }
            }
            return
        }

        // 松手：取消"亮区继续长"；铺开没走完的补上，再按短/长各自的时长淡掉。
        fillTask?.cancel()
        let elapsed = Date().timeIntervalSince(pressedAt)
        let held = elapsed >= PressTiming.washFillStart
        let wait = max(0, PressTiming.washSettled - elapsed)
        releaseTask = Task { @MainActor in
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.easeOut(duration: held ? PressTiming.holdFade : PressTiming.tapFade)) {
                washAlpha = 0
            }
        }
    }

    @ViewBuilder private var rowWash: some View {
        // 直角亮带：高度一直是整行，只有宽度在变（所以不会“向上下扩散”）。
        // 底层 = 短按那一层（18%）；亮区 = 长按那一层（叠上去合起来 37%，等价 LP 的对比度），
        // 按下 0.30s（长按门槛）后以 33% 宽出现在手指一带（0.41），再往两边长满（两端是弧）。
        ZStack {
            PressWashShape(progress: reduceMotion ? 1 : washProgress,
                           startHalf: PressTiming.washStartWidth / 2,
                           endHalf: 0.5)
                .fill(Color.primary)
                .opacity(washAlpha)
            PressWashShape(progress: reduceMotion ? 1 : fillProgress,
                           startHalf: PressTiming.washFillRatio / 2,
                           endHalf: max(PressTiming.washAnchor,
                                        1 - PressTiming.washAnchor),
                           anchor: PressTiming.washAnchor,
                           arcRadius: PressTiming.washArcRadius)
                .fill(Color.primary)
                .opacity(fillShown
                         ? washAlpha * (PressTiming.washFillAlpha / PressTiming.washAlphaTap)
                         : 0)
        }
        // 长满时亮带会超出行的左右边界（弧的圆头落到行外，可见边缘才齐边）——
        // 不做 `.clipped()`（那是 v2.4.183 误判的左滑元凶），也不影响点击：
        // 越界那段在屏幕边缘之外，而这一层本来就不接收触摸。
        .allowsHitTesting(false)
    }
}

/// 按压亮带：直角矩形或"两端是弧"的带子，高度始终铺满整行。
///
/// 用**半宽**参数化（都是"整行宽度的比例"）：
///   · 短按底色：半宽 0.26 → 0.50，左右对称，长满 = 整行（52% → 100%），直角；
///   · 长按亮区：半宽 0.165 → 0.59，中心在 0.41，`arcRadius > 0` → 两端是半径 85pt 的弧。
///     长满时左右各**超出行 `overshoot`**，让弧的"圆头"落到行外 ——
///     可见部分就是齐边矩形，和 LP 的前缘一样（它是跑过屏幕边缘被切掉的），
///     收尾不会再把圆角往回收。几何在 `PressWashGeometry`（纯函数，SelfTest 有护栏）。
///
/// 第六十一轮之前（v2.4.183）是"画到行外 + `.clipped()`"，那一版老板说动画非常好；
/// 现在用同样的观感，但不做裁剪（裁剪是当时误判的左滑元凶，其实与左滑无关）。
struct PressWashShape: Shape {
    var progress: Double
    /// 起手半宽（整行比例）
    var startHalf: Double
    /// 终态半宽（整行比例）；0.5 = 左右对称长满整行
    var endHalf: Double
    /// 中心在整行宽度的哪个比例处。
    var anchor: Double = 0.5
    /// 两端的弧半径（pt）；0 = 直角。
    var arcRadius: CGFloat = 0

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // 终态的弧半径（行宽不够时按行宽收），长满时用它算"要超出行多少才齐边"。
        let rBase = min(CGFloat(PressWashGeometry.arcRadius(progress: progress,
                                                            base: Double(arcRadius))),
                        max(rect.width / 2, 0.5))
        // 长满时两端各超出这么多，弧的圆头才落到行外 → 可见边缘齐边、不留缺口。
        let over = CGFloat(PressWashGeometry.overshoot(radius: Double(rBase),
                                                       rowHeight: Double(rect.height)))
        let span = PressWashGeometry.span(progress: progress,
                                          startHalf: startHalf,
                                          endHalf: endHalf,
                                          anchor: anchor,
                                          width: Double(rect.width),
                                          overshoot: Double(over))
        let x0 = rect.minX + CGFloat(span.x0)
        let x1 = rect.minX + CGFloat(span.x1)
        guard x1 - x0 >= 0.5 else { return Path() }

        guard rBase > 0.5, rect.height > 1 else {
            return Path(CGRect(x: x0, y: rect.minY, width: x1 - x0, height: rect.height))
        }

        // 两端各画一段圆弧：弧半径通常大于行高一半，按解析式取"行内那段"。
        let halfH = rect.height / 2
        let r = min(rBase, max((x1 - x0) / 2, 0.5))
        let inset = CGFloat(PressWashGeometry.arcInset(radius: Double(r),
                                                       halfHeight: Double(halfH)))
        let steps = 16
        var path = Path()
        path.move(to: CGPoint(x: x0 + inset, y: rect.minY))
        path.addLine(to: CGPoint(x: x1 - inset, y: rect.minY))
        for i in 1...steps {                     // 右端的弧
            let dy = -halfH + 2 * halfH * CGFloat(i) / CGFloat(steps)
            let bulge = r - sqrt(max(0, r * r - dy * dy))
            path.addLine(to: CGPoint(x: x1 - bulge, y: rect.midY + dy))
        }
        path.addLine(to: CGPoint(x: x0 + inset, y: rect.maxY))
        for i in 1...steps {                     // 左端的弧
            let dy = halfH - 2 * halfH * CGFloat(i) / CGFloat(steps)
            let bulge = r - sqrt(max(0, r * r - dy * dy))
            path.addLine(to: CGPoint(x: x0 + bulge, y: rect.midY + dy))
        }
        path.closeSubpath()
        return path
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
/// 所以现在**按列表分流**：有左滑的列表用 `.rowPressSwipeable`（不挂这个探针），
/// 其它列表照旧（点了立刻亮）。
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

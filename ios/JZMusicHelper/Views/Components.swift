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

// MARK: - 按压反馈（老板反馈 ③ / r65 反馈 ⑨ / 第三十二轮：对齐 Light Player）

/// 全 App 统一的按压反馈：按下缩到 0.95、压暗到 0.78，松手弹回。
///
/// 为什么不用 `.plain`：`.plain` 把系统的按下高亮也一起去掉了，行/卡片点下去毫无反馈，
/// 加上"卡了一下"的体感就变成"点了没反应"。第三十三轮起普通点击不再配触觉——
/// 老板明确要 Light Player 那种"亮一下"的高亮，不是震动。
///
/// 第三十二轮（2026-11-18，老板对着 Light Player 录屏）：按下要"一按就有"——
/// 下落压到 0.14s 的紧 spring，松手才用 0.30s 的慢一档 spring 顶回来；
/// 两边用同一条曲线会显得"按下去和弹回来一样软"，没有手感。
struct PressFeedbackButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    var dim: Double = 0.78

    func makeBody(configuration: Configuration) -> some View {
        PressVisual(isPressed: configuration.isPressed, scale: scale, dim: dim) {
            configuration.label
        }
    }
}

/// 按压态的最短可见时长。
///
/// 第三十七轮：快速点按时 `isPressed` 可能在同一帧内 true→false，0.14s 的下压动画
/// 还没来得及起帧就被回弹覆盖。这里把"是否显示按压态"从 `isPressed` 解耦成本地 `shown`：
/// 按下立刻 `shown = true`；松手时若按下时长不足 `PressTiming.minVisible`，
/// 用可取消的 Task 补齐再回落——短按也一定亮够 160ms。
private struct PressVisual<Content: View>: View {

    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?

    init(isPressed: Bool, scale: CGFloat, dim: Double,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.content = content()
    }

    var body: some View {
        content
            // 关掉所在 UIScrollView 的 delaysContentTouches：短按也能当帧收到 isPressed
            .background(ScrollTouchFix().frame(width: 1, height: 1))
            // Reduce Motion：不做缩放，用更明显的压暗代替
            .scaleEffect(reduceMotion ? 1 : (shown ? scale : 1))
            .opacity(shown ? (reduceMotion ? min(dim, 0.62) : dim) : 1)
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if pressed {
                    pressedAt = Date()
                    withAnimation(Tokens.Motion.pressDown) { shown = true }
                } else {
                    let hold = PressTiming.holdAfterRelease(
                        elapsed: Date().timeIntervalSince(pressedAt),
                        minVisible: PressTiming.minVisible)
                    releaseTask = Task { @MainActor in
                        if hold > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation(Tokens.Motion.pressUp) { shown = false }
                    }
                }
            }
    }
}

extension ButtonStyle where Self == PressFeedbackButtonStyle {
    /// 用法：`.buttonStyle(.press)`
    static var press: PressFeedbackButtonStyle { PressFeedbackButtonStyle() }
    /// 大块卡片用更轻的缩放（整张卡缩 0.95 会显得晃）
    static var pressSubtle: PressFeedbackButtonStyle {
        PressFeedbackButtonStyle(scale: 0.968, dim: 0.90)
    }
}

/// 文字链接的按压反馈（2026-12-05，老板：点播放页的歌手名要"强且舒服"）。
///
/// 和 `.press` 同一套节奏（按下 0.14s 紧 spring、松手 0.30s 慢 spring），但动作相反：
/// 普通按钮是"压暗 + 缩小"，文字链接压暗会像"变灰失效"，所以这里改成
/// **亮起来 + 弹出一枚极淡的胶囊底 + 轻微缩到 0.97**——按下有明确的"被选中"感，
/// 又不会因为字太小而显得跳。不做触觉：普通点击不配震动是 App 的既定口径。
struct LinkPressButtonStyle: ButtonStyle {
    /// 文字基色（按下时提到不透明）
    var tint: Color = .white
    /// 常态不透明度（播放页歌手是 0.66）
    var idleOpacity: Double = 0.66
    /// 按下时那层胶囊底的强度
    var wash: Double = 0.12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint.opacity(configuration.isPressed ? 1.0 : idleOpacity))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background {
                Capsule(style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? wash : 0))
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(Capsule(style: .continuous))
            .animation(configuration.isPressed ? Tokens.Motion.pressDown : Tokens.Motion.pressUp,
                       value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == LinkPressButtonStyle {
    /// 用法：`.buttonStyle(.linkPress)`
    static var linkPress: LinkPressButtonStyle { LinkPressButtonStyle() }
}

/// 列表行 / 卡片专用：按下时从落点冒出一颗小亮斑，0.50s 慢慢扩满整条、亮到 30%，松手 0.40s 退掉。
///
/// 第三十七轮（老板真机：长按 OK、短按几乎没反馈）：
/// 两个原因叠加——
/// ① SwiftUI 的 ScrollView 背后是 UIScrollView，`delaysContentTouches` 默认 true，
///    快速点按时 `isPressed` 的 true 态可能撑不到渲染就被松手覆盖；
/// ② 0.14s 的下压动画来不及起帧。
/// 修法：行里挂一个 0×0 的 `ScrollTouchFix`，把所在 UIScrollView 的
/// `delaysContentTouches` 关掉（按下当帧就来）；再给高亮一个最短可见时长
/// `PressTiming.minVisibleRow`（0.22s），松手不足就补齐再淡出。
struct RowPressButtonStyle: ButtonStyle {
    var highlight: Double = 0.30
    /// 第五十四轮：16 → **0**。LP 的高亮是**通栏直角色带**（逐 y 扫边缘都到 0/539），
    /// 我们是 16pt 圆角、上下各缩进 12px——轮廓不同是最容易被读成"体感不一样"的地方。
    var cornerRadius: CGFloat = 0
    /// 第四十六轮：这一行点下去会不会弹播放页。
    /// true = 高亮铺满后**不做恢复**，一直亮到被播放页盖住再无声清掉（点歌条用）；
    /// false = 照旧铺满后 0.11s 淡回（歌词行、联想行、歌单行这些没有页面接管的）。
    var handsOffToPage: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(RipplePressModifier(isPressed: configuration.isPressed,
                                          highlight: highlight,
                                          cornerRadius: cornerRadius,
                                          handsOffToPage: handsOffToPage))
    }
}

extension ButtonStyle where Self == RowPressButtonStyle {
    /// 用法（列表行）：`Button { … } label: { SongRow(song: song) }.buttonStyle(.rowPress)`
    static var rowPress: RowPressButtonStyle { RowPressButtonStyle() }
    /// 用法（点歌条）：第五十一轮起**也做恢复**——老板对照 Light Player：
    /// "点击后高亮后恢复"。播放页仍按 `rowActionDelay`（0.22s）弹，
    /// 铺满 0.08 + 淡回 0.11 先走完，留约 30ms 让眼睛看到恢复。
    static var rowPressToPage: RowPressButtonStyle { RowPressButtonStyle() }
}

// MARK: - 从落点扩散的高亮

struct RipplePressModifier: ViewModifier {

    let isPressed: Bool
    var highlight: Double = 0.30
    /// 第五十四轮：16 → **0**，跟 `RowPressButtonStyle` 一起改成通栏直角。
    var cornerRadius: CGFloat = 0
    /// 焦点（第五十一轮）：点歌条已恢复，这个开关暂时只有测试在用；
    /// 保留它是因为"交给下一页盖住"在别的入口仍可能需要。
    var handsOffToPage: Bool = false

    /// 手势记下的落点；手势没来时 `activeOrigin` 为 nil，用条目中心兜底
    @State private var origin: CGPoint = .zero
    @State private var hasOrigin = false
    @State private var activeOrigin: CGPoint?
    @State private var pressID = 0
    @State private var glow: Double = 0
    @State private var pressedAt = Date()
    /// 短按松手时换一块"快速铺满"的 RippleFill，从当前进度接着长，不再从 0 重来
    @State private var fastRestart = false
    @State private var restartProgress: Double = 0
    @State private var restartDuration: Double = PressTiming.fastRipple
    /// 铺满后的延迟淡出；下一次按下要能取消它，否则快速连点会被上一次的淡出拖暗
    @State private var releaseTask: Task<Void, Never>?
    /// 第四十五轮：这一下是"滑"不是"点"——起手底色已经亮过，滑动时必须立刻收掉，否则整行会闪
    @State private var scrollCancelled = false
    /// 第五十一轮：按下已到、但落点还没到——先挂起，等手势给落点再起步（杜绝"先中心、再重启"的双闪）
    @State private var pendingStart = false
    /// 第五十二轮：整行底层 wash 的淡入进度（Light Player 是"底 + 核心"两层）
    @State private var baseGlow: Double = 0

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    // 第五十二轮：整行底层 wash。它不依赖落点，按下就能开始淡入；
                    // 核心圆等落点到了再起步。LP 实测：底 ≈ 18%，核心 ≈ 31%。
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(highlight * PressTiming.baseWash))
                        .opacity(baseGlow)
                    GeometryReader { geo in
                        if pressID > 0 {
                            RippleFill(origin: activeOrigin,
                                       size: geo.size,
                                       color: Color.primary.opacity(highlight * PressTiming.coreWash),
                                       startProgress: fastRestart ? restartProgress : 0,
                                       duration: fastRestart ? restartDuration : PressTiming.slowRipple)
                                .id(pressID)
                                .opacity(glow)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
            // 关掉所在 UIScrollView 的 delaysContentTouches：短按也能当帧收到 isPressed
            .background(ScrollTouchFix().frame(width: 1, height: 1))
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        // 只记落点，不负责亮灭——就算手势在竞争里被取消，高亮也不会卡住
                        if !hasOrigin {
                            origin = value.startLocation
                            hasOrigin = true
                            // 第五十一轮：落点到了才启动。原来的写法是"先画中心、再重启到手指"，
                            // 长按时会看到闪两次（老板 2026-12-05 反馈）。
                            if pendingStart {
                                pendingStart = false
                                activeOrigin = origin
                                pressID += 1
                                glow = 1
                            }
                        }
                        // 第四十五轮：**手指在滑，不是点** → 立刻把高亮收掉。
                        // 起手底色让"按下"当帧就亮 45%，如果不管滑动，滑列表时整行会闪一下
                        // （以前起手是几乎看不见的暗点，所以这个误亮没人发现）。
                        // 8pt 是普通点按的手指抖动上限，超过就当滚动（用平方比，避开 CGFloat 重载）
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if !scrollCancelled, glow > 0, dx * dx + dy * dy > 64 {
                            scrollCancelled = true
                            releaseTask?.cancel()
                            withAnimation(.easeOut(duration: 0.10)) { glow = 0; baseGlow = 0 }
                        }
                    }
                    .onEnded { _ in
                        hasOrigin = false
                        scrollCancelled = false
                    }
            )
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if pressed {
                    pressedAt = Date()
                    fastRestart = false
                    restartProgress = 0
                    scrollCancelled = false   // 每次按下都复位：否则滑动收掉一次后会一直卡满亮
                    // 底层先淡入（不需要落点）；核心等落点到了再起步
                    withAnimation(.easeOut(duration: PressTiming.baseFadeIn)) { baseGlow = 1 }
                    if hasOrigin {
                        // 手势先到：落点已经有了，直接就位起步
                        activeOrigin = origin
                        pressID += 1
                        glow = 1
                    } else {
                        // 手势还没来：等它一帧再起步；等不到才退回中心。
                        // 绝不在"中心"和"手指"之间重启第二次——那就是长按双闪。
                        pendingStart = true
                        DispatchQueue.main.async {
                            guard pendingStart else { return }
                            pendingStart = false
                            activeOrigin = nil
                            pressID += 1
                            glow = 1
                        }
                    }
                } else {
                    // 滑动收掉的高亮不再走收尾动画——否则松手又闪一下
                    if scrollCancelled { return }
                    // 第五十一轮：还没起步就松手（极快点按）——底层也一起收掉，不补闪
                    if pendingStart {
                        pendingStart = false
                        withAnimation(.easeOut(duration: 0.10)) { baseGlow = 0 }
                        return
                    }
                    // 关键：短按也要**铺满整条**，只是比长按快——不是停在半截再淡出。
                    // 第四十五轮：短按 0.08s 铺满。
                    // 第五十一轮：**所有行都恢复**（老板对照 Light Player："点击后高亮后恢复"）。
                    // 对会弹播放页的行，恢复在 0.19s 走完，播放页 0.22s 才弹——中间留一帧空档。
                    let plan = PressTiming.ripplePlan(
                        elapsed: Date().timeIntervalSince(pressedAt),
                        handsOffToPage: handsOffToPage)
                    if plan.restart {
                        fastRestart = true
                        restartProgress = plan.startProgress
                        restartDuration = plan.duration
                        pressID += 1
                    }
                    releaseTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: UInt64(plan.waitBeforeFade * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        if plan.fade > 0 {
                            withAnimation(.easeOut(duration: plan.fade)) { glow = 0; baseGlow = 0 }
                        } else {
                            // 交给播放页：此刻这一行已经被盖住，硬清不会被人看到
                            glow = 0
                            baseGlow = 0
                        }
                    }
                }
            }
    }
}

/// 一块从 `origin` 扩到盖住整个 `size` 的圆形亮色；由外层的圆角矩形裁掉。
private struct RippleFill: View {
    /// nil = 没有落点（手势没来），从条目中心长
    let origin: CGPoint?
    let size: CGSize
    let color: Color
    /// 从当前进度接着长（短按松手后快速铺满用）
    let startProgress: Double
    let duration: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        let point = origin ?? CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = max(point.x, size.width - point.x)
        let dy = max(point.y, size.height - point.y)
        // 盖满这条行需要的半径
        let cover = max(24, (dx * dx + dy * dy).squareRoot() * 1.02)
        // 第四十九轮：画得比盖满半径更大——渐变到 `rippleSolidStop`(0.38) 才开始淡，
        // 所以"实心部分"正好等于盖满半径；铺满时整行均匀，柔边落在行外，不会四角发淡。
        let draw = cover / PressTiming.rippleSolidStop
        let p0 = min(max(startProgress, 0), 1)
        // 起手画布缩放：用 `rippleStartUnitScale`，不是 `rippleStartScale`。
        // 第五十轮修正：这个圆画到 cover/0.38 那么大，缩放乘的是画布；
        // 直接拿 0.30 会变成 0.30/0.38 ≈ 0.79 倍行宽——第一帧就糊满，扩散消失。
        let unit = PressTiming.rippleStartUnitScale
        let scale0 = unit + (1 - unit) * p0
        let opacity0 = PressTiming.rippleStartOpacity
            + (1 - PressTiming.rippleStartOpacity) * p0
        // 宽羽化：实心到 0.38，再一路淡到 0。比 v2.4.150 的 0.68 宽一倍多。
        let soft = RadialGradient(
            gradient: Gradient(stops: [
                .init(color: color, location: 0),
                .init(color: color, location: PressTiming.rippleSolidStop),
                .init(color: color.opacity(0), location: 1)
            ]),
            center: .center,
            startRadius: 0,
            endRadius: draw)
        return Circle()
            .fill(soft)
            .frame(width: draw * 2, height: draw * 2)
            .position(point)
            // 起点不是"全亮突然出现"：先是一小片偏暗的光，边淡入边铺满。
            // 短按松手时 startProgress 接上当前进度，用 0.08s 铺满；长按 0.45s。
            // 第四十九轮：两种都走 easeOut（前快后慢）——参考就是这个节奏。
            .scaleEffect(reduceMotion ? 1 : (expanded ? 1 : scale0))
            .opacity(reduceMotion ? (expanded ? 1 : 0) : (expanded ? 1 : opacity0))
            .onAppear {
                let curve: Animation = reduceMotion
                    ? .easeOut(duration: 0.20)
                    : .easeOut(duration: duration)
                withAnimation(curve) {
                    expanded = true
                }
            }
            .accessibilityHidden(true)
    }
}

/// 0×0 的探针：找到自己所在的 `UIScrollView`，把 `delaysContentTouches` 关掉。
///
/// SwiftUI 的 ScrollView 背后就是 UIScrollView，默认延迟把触摸交给内容（为了区分滚动），
/// 快速点按时按钮的 `isPressed` 的 true 态可能撑不到渲染。关掉以后按下当帧就到，
/// 滚动仍然正常（手指一动 ScrollView 还是会接管）。
private struct ScrollTouchFix: UIViewRepresentable {

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        // make 的时候还没进视图树，等一拍再往上找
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

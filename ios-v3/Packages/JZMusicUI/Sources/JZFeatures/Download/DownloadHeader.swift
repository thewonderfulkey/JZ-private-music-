import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页固定头（从 `DownloadRow.swift` 拆出，满足 G06 文件 600 行上限）：
/// 大标题「下载」+ 96 渐变头图（我的下载 / 摘要 / 播放全部·随机）+ 保存位置 breadcrumb + 导入/编辑 + 歌手胶囊条 + 未解决 + 本页搜索。

/// 下载页固定 header（U55）：大标题「下载」+ 96 渐变头图（我的下载 / 摘要 / 播放全部·随机）
/// + 保存位置与路径 + 编辑 + 歌手胶囊条 + 未解决 + 本页搜索。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 搜索框聚焦（键盘弹起）时收起标题/头图/路径行：U55 的 96 头图 + 路径 + 歌手条 + 搜索行约 380pt，
    /// 加上键盘后列表会被挤到 0 高（probe run5/run94：搜 yest 后看不到 Yesterday）。收起大块、保留搜索/歌手/未解决,
    /// 列表在键盘上方仍有可见结果区。搜索框不在条件里（G07），焦点不会因收起而丢。
    @FocusState private var searchFocused: Bool
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onUnresolved: () -> Void
    private let onSaveLocation: () -> Void
    private let onImport: () -> Void

    init(model: DownloadModel,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onUnresolved: @escaping () -> Void,
         onSaveLocation: @escaping () -> Void,
         onImport: @escaping () -> Void = {}) {
        self.model = model
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onUnresolved = onUnresolved
        self.onSaveLocation = onSaveLocation
        self.onImport = onImport
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            topBlock
            artistBar
            footerRow
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    /// 标题 + 96 渐变大卡 + 保存位置/编辑（搜索聚焦时高度收到 0；整块留在视图树里，搜索框身份不变）。
    private var topBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title
            banner
            locationRow
        }
        .frame(height: searchFocused ? CGFloat(0) : nil, alignment: .top)
        .clipped()
        .opacity(searchFocused ? 0 : 1)
        .accessibilityHidden(searchFocused)
    }

    private var title: some View {
        Text("下载")
            .font(Typography.pageTitle)
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityIdentifier("screen.downloads")
    }

    private var banner: some View {
        HStack(spacing: Spacing.m) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Palette.accent.opacity(0.85),
                                                Palette.accent.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                Image(systemName: "arrow.down.circle.fill")
                    .font(Typography.largeSymbol)
                    .foregroundStyle(Color.white)
            }
            .frame(width: DownloadHeaderMetrics.artworkSide,
                   height: DownloadHeaderMetrics.artworkSide)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("我的下载")
                    .font(Typography.sectionTitle.weight(.bold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("downloads.banner.title")
                summaryLine
                HStack(spacing: Spacing.s) {
                    chip("播放全部", symbol: "play.fill", identifier: "downloads.playAll",
                         action: onPlayAll)
                    chip("随机", symbol: "shuffle", identifier: "downloads.shuffle",
                         action: onShuffle)
                }
                .padding(.top, Spacing.xs)
            }
            Spacer(minLength: 0)
        }
    }

    /// 摘要：N 首 · 时长 · 体积（已完成口径；曲数/体积标识沿用 `downloads.count`/`downloads.size`）。
    private var summaryLine: some View {
        HStack(spacing: Spacing.xs) {
            Text("\(model.completedCount) 首")
                .accessibilityIdentifier("downloads.count")
            Text("·")
                .accessibilityHidden(true)
            if !durationText.isEmpty {
                Text(durationText)
                    .accessibilityIdentifier("downloads.duration")
                Text("·")
                    .accessibilityHidden(true)
            }
            Text(ByteText.megabytes(model.completedBytes))
                .accessibilityIdentifier("downloads.size")
        }
        .font(Typography.caption)
        .foregroundStyle(Palette.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private var durationText: String {
        DownloadListQuery.durationText(model.completedSeconds)
    }

    private var locationRow: some View {
        // 真机回访：默认路径 `JZ 音乐 › Download/Music` 在 393pt 屏被截成 `JZ 音乐 › Downloa…`。
        // 压缩本行间距/按钮内边距，并给路径最小缩放兜底，让完整路径与「导入/编辑」同排可见。
        HStack(spacing: Spacing.xs) {
            Button(action: onSaveLocation) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder")
                    Text("保存位置")
                    Image(systemName: "chevron.right")
                }
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.saveLocation")
            .accessibilityLabel("保存位置")

            // G-4：路径只显示一条 breadcrumb（独立可读元素，保留既有 `downloads.path` 标识）；
            // 点它左边的「保存位置」按钮打开设置/保存位置弹层，两者不再各显示一份重复路径。
            Text(DownloadBreadcrumb.text(for: model.saveLocation))
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
                .accessibilityIdentifier("downloads.path")

            Spacer(minLength: Spacing.xs)

            Button(action: onImport) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "square.and.arrow.down")
                    Text("导入")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: DownloadHeaderMetrics.chipHeight)
                .background(Palette.surface)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.importEntry")

            Button {
                model.isEditing.toggle()
                model.selection.removeAll()
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: model.isEditing ? "checkmark" : "checklist")
                    Text(model.isEditing ? "完成" : "编辑")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: DownloadHeaderMetrics.chipHeight)
                .background(Palette.surface)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.edit")
        }
    }

    /// 歌手胶囊条（旧版同款）：「全部」+「全部歌手」菜单 + 每位歌手胶囊；横向滑动。
    private var artistBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                artistChip(name: nil, title: "全部")
                artistMenu
                ForEach(model.artists, id: \.self) { name in
                    artistChip(name: name, title: name)
                }
            }
        }
    }

    private func artistChip(name: String?, title: String) -> some View {
        let active = model.selectedArtist == name
        return Button {
            model.selectedArtist = name
        } label: {
            Text(title)
                .font(Typography.caption.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Palette.onAccent : Palette.primaryText)
                .lineLimit(1)
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: DownloadHeaderMetrics.chipHeight)
                .background(Capsule().fill(active ? Palette.accentFill : Palette.surface))
                .overlay(
                    Capsule().strokeBorder(active ? Color.clear
                                                  : Palette.primaryText.opacity(0.10),
                                           lineWidth: 0.5)
                )
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(name ?? "全部歌手")
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .accessibilityIdentifier(name.map { "downloads.artistChip.\($0)" }
                                 ?? "downloads.artistChip.all")
        .animation(reduceMotion ? nil : .spring(response: MotionPolicies.chipSelectResponse,
                                                      dampingFraction: MotionPolicies.chipSelectDamping),
                       value: active)
    }

    private var artistMenu: some View {
        Menu {
            Button("全部歌手") {
                model.selectedArtist = nil
            }
            .accessibilityIdentifier("downloads.artist.all")
            ForEach(model.artists, id: \.self) { name in
                Button(name) {
                    model.selectedArtist = name
                }
                .accessibilityIdentifier("downloads.artist.\(name)")
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(model.selectedArtist ?? "全部歌手").lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(Typography.micro)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: DownloadHeaderMetrics.chipHeight)
            .background(Palette.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
        }
        .accessibilityIdentifier("downloads.artistFilter")
    }

    private var footerRow: some View {
        HStack(spacing: Spacing.s) {
            searchField
            chip(unresolvedTitle, symbol: "exclamationmark.bubble",
                 identifier: "downloads.unresolved", action: onUnresolved)
        }
    }

    private func chip(_ title: String, symbol: String, identifier: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
                    .lineLimit(1)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: DownloadHeaderMetrics.chipHeight)
            .background(Palette.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }

    private var unresolvedTitle: String {
        let title = FailureCopy.downloadUnresolved
        guard model.unresolvedCount > 0 else { return title }
        return title + " " + String(model.unresolvedCount)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField("搜歌名、歌手、专辑", text: $model.query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searchFocused)
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

private enum DownloadHeaderMetrics {
    static let artworkSide: CGFloat = 96
    static let chipHeight: CGFloat = 34
}

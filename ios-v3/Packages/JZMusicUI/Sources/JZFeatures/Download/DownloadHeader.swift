import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页头部（旧版 `DownloadsTabView.header` 同款）：96 渐变头图（我的下载 / 摘要 /
/// 播放全部·随机）+ 保存位置路径行（面包屑 + 子目录摘要）+ 歌手胶囊条（带曲数）。
/// 作为 List 首行随列表一起滚走；大标题「下载」由系统 `.navigationTitle` 承担并自动折叠。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onSaveLocation: () -> Void

    init(model: DownloadModel,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onSaveLocation: @escaping () -> Void) {
        self.model = model
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onSaveLocation = onSaveLocation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            banner
            locationRow
            artistBar
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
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
                // `screen.downloads` 挂在可见的头图标题上（系统导航标题无法挂标识）。
                Text("我的下载")
                    .font(Typography.sectionTitle.weight(.bold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen.downloads")
                summaryLine
                HStack(spacing: Spacing.s) {
                    DownloadChipButton(title: "播放全部", symbol: "play.fill",
                                       identifier: "downloads.playAll", action: onPlayAll)
                    DownloadChipButton(title: "随机", symbol: "shuffle",
                                       identifier: "downloads.shuffle", action: onShuffle)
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

    /// 路径一行：保存位置入口 + 面包屑 + 子目录摘要（旧版同款）。
    private var locationRow: some View {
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
            // 点它左边的「保存位置」按钮打开设置/保存位置弹层。
            Text(DownloadBreadcrumb.text(for: model.saveLocation))
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
                .accessibilityIdentifier("downloads.path")

            Text("·")
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)

            Text(DownloadPolicies.foldersSummary)
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 0)
        }
    }

    /// 歌手胶囊条（旧版同款）：「全部」+ 条数最多的前 12 位（带曲数）+「全部歌手」菜单；横向滑动。
    private var artistBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                artistChip(name: nil, title: "全部", count: model.items.count)
                ForEach(chipGroups) { group in
                    artistChip(name: group.name, title: group.name, count: group.count)
                }
                artistMenu
            }
        }
    }

    /// 歌手 + 曲数（曲数走 `DownloadListQuery.artistCounts` 的单一口径，不在视图里 filter 整列）。
    private struct ArtistGroup: Identifiable {
        let name: String
        let count: Int
        var id: String { name }
    }

    private var allArtistGroups: [ArtistGroup] {
        let counts = DownloadListQuery.artistCounts(model.items)
        return model.artists
            .map { ArtistGroup(name: $0, count: counts[$0] ?? 0) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
    }

    /// 顶部只渲染前 12 位；当前选中的不在前 12 时补到最前（旧版同款，避免 887 首的几百位歌手全建视图）。
    private var chipGroups: [ArtistGroup] {
        let top = Array(allArtistGroups.prefix(DownloadPolicies.headerArtistChips))
        guard let selected = model.selectedArtist,
              !top.contains(where: { $0.name == selected }),
              let extra = allArtistGroups.first(where: { $0.name == selected }) else {
            return top
        }
        return [extra] + top
    }

    private func artistChip(name: String?, title: String, count: Int) -> some View {
        let active = model.selectedArtist == name
        return Button {
            model.selectedArtist = name
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.caption.weight(active ? .semibold : .regular))
                    .lineLimit(1)
                Text("\(count)")
                    .font(Typography.micro)
                    .foregroundStyle(active ? Palette.onAccent.opacity(0.85)
                                            : Palette.secondaryText)
            }
            .foregroundStyle(active ? Palette.onAccent : Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: DownloadHeaderMetrics.artistChipHeight)
            .background(Capsule().fill(active ? Palette.accentFill : Palette.surface))
            .overlay(
                Capsule().strokeBorder(active ? Color.clear
                                              : Palette.primaryText.opacity(0.10),
                                       lineWidth: 0.5)
            )
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(name.map { "\($0)，\(count) 首" } ?? "全部歌手，\(count) 首")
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
            .frame(minHeight: DownloadHeaderMetrics.artistChipHeight)
            .background(Palette.surface)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5))
        }
        .accessibilityIdentifier("downloads.artistFilter")
    }
}

/// 下载页搜索抽屉（旧版 `.searchable(placement: .navigationBarDrawer(displayMode: .always))`
/// 的位置）：固定在导航栏下方、列表头部之上；页头随列表滚走时搜索仍可用。
/// 搜索框用自定义 TextField 保留 `downloads.search` 标识（系统 `.searchable` 无法挂该标识，
/// 既有导入/下载 UI 判据按标识定位）。与「未解决」入口同行。
struct DownloadSearchRow: View {
    @Bindable private var model: DownloadModel
    /// 搜索框焦点由下载页持有：聚焦时列表页头（96 卡/路径/歌手条）折叠，键盘弹起后结果不被页头挤出屏幕。
    private let focus: FocusState<Bool>.Binding
    private let onUnresolved: () -> Void

    init(model: DownloadModel, focus: FocusState<Bool>.Binding,
         onUnresolved: @escaping () -> Void) {
        self.model = model
        self.focus = focus
        self.onUnresolved = onUnresolved
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            searchField
            DownloadChipButton(title: unresolvedTitle,
                               symbol: "exclamationmark.bubble",
                               identifier: "downloads.unresolved",
                               action: onUnresolved)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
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
                .focused(focus)
                .submitLabel(.search)
                // 与旧版 `.searchable` 一致：回车提交即收起键盘；页头（歌手胶囊/全部歌手）随之恢复，
                // 搜索 + 歌手筛选仍可组合使用（键盘在时页头按需求 §1.1 折叠，避免把结果挤出屏幕）。
                .onSubmit { focus.wrappedValue = false }
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

/// 下载页胶囊按钮（播放全部 / 随机 / 未解决同款；`.jzPress` 反馈）。
private struct DownloadChipButton: View {
    let title: String
    let symbol: String
    let identifier: String
    let action: () -> Void

    var body: some View {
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
}

private enum DownloadHeaderMetrics {
    static let artworkSide: CGFloat = 96
    static let chipHeight: CGFloat = 34
    static let artistChipHeight: CGFloat = 44
}

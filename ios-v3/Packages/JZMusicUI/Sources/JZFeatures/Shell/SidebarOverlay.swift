import SwiftUI
import JZCore
import JZUI

/// 全屏侧边抽屉（FR-SLEEP-001 / FR-APP-010；M7-S3；M8-10 T10 加导入歌单入口）。
///
/// - 覆盖整屏（含底栏）：黑遮罩 0.45 点按关闭；面板宽约 300，从左侧滑入，支持左滑关闭；
/// - 内容只在安全区内（不复刻「太靠顶」旧问题），只放品牌 + 导入歌单 + 助眠入口；
/// - 没有任何未实现入口/占位文案（G26 R4）。
@MainActor
struct SidebarOverlay: View {
    @Binding private var isOpen: Bool
    private let onImportPlaylist: () -> Void
    private let onSleep: () -> Void
    private let importedPlaylistCount: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0

    init(isOpen: Binding<Bool>,
         importedPlaylistCount: Int,
         onImportPlaylist: @escaping () -> Void,
         onSleep: @escaping () -> Void) {
        _isOpen = isOpen
        self.importedPlaylistCount = importedPlaylistCount
        self.onImportPlaylist = onImportPlaylist
        self.onSleep = onSleep
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if isOpen {
                scrim
                    .transition(.opacity)
                panel
                    .transition(reduceMotion ? AnyTransition.identity : .move(edge: .leading))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : Animation.easeOut(duration: SleepMetrics.stateAnimation),
                   value: isOpen)
    }

    // MARK: - 遮罩（点按关闭；a11y 读作取消）

    private var scrim: some View {
        Button {
            isOpen = false
        } label: {
            Color.black.opacity(SleepMetrics.scrimOpacity)
                .ignoresSafeArea()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain) // gate-g33-ok 整屏遮罩点按关闭层，缩放/压暗整屏会变形
        .accessibilityLabel(Text(SleepCopy.cancel))
        .accessibilityIdentifier("sidebar.scrim")
    }

    // MARK: - 面板（品牌 + 唯一入口；左滑关闭）

    private var panel: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            brandBlock
            VStack(spacing: Spacing.s) {
                importPlaylistEntry
                sleepEntry
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.l)
        .frame(width: SleepMetrics.sidebarWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.surface.ignoresSafeArea())
        .offset(x: dragOffset)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: SleepMetrics.dragStart)
                .onChanged { value in
                    dragOffset = min(0, value.translation.width)
                }
                .onEnded { value in
                    if value.translation.width < -SleepMetrics.dismissDrag {
                        isOpen = false
                    }
                    dragOffset = 0
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar.panel")
    }

    private var brandBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(SleepCopy.sidebarBrand)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("sidebar.brand")
            Text(SleepCopy.sidebarTagline)
                .font(Typography.subtitle)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    private var importPlaylistEntry: some View {
        sidebarEntry(title: PlaylistImportCopy.importTitle,
                     subtitle: PlaylistImportCopy.sidebarSubtitle(count: importedPlaylistCount),
                     symbol: "square.and.arrow.down",
                     identifier: "sidebar.playlistImport.entry", // gate-g26-ok M8-10 T10 老板要求：发现页侧栏新增导入歌单入口
                     accessibilityLabel: PlaylistImportCopy.importTitle,
                     action: onImportPlaylist)
    }

    private var sleepEntry: some View {
        sidebarEntry(title: SleepCopy.sidebarEntryTitle,
                     subtitle: SleepCopy.sidebarEntrySubtitle,
                     symbol: "moon.zzz.fill",
                     identifier: "sidebar.sleep.entry",
                     accessibilityLabel: SleepCopy.soundAccessibilityLabel(SleepCopy.sidebarEntryTitle,
                                                                            category: SleepCopy.sidebarEntrySubtitle),
                     action: onSleep)
    }

    /// 侧栏统一入口卡片（唯一版式；导入歌单/助眠共用）。
    private func sidebarEntry(title: String,
                              subtitle: String,
                              symbol: String,
                              identifier: String,
                              accessibilityLabel: String,
                              action: @escaping () -> Void) -> some View {
        Button {
            isOpen = false
            action()
        } label: {
            HStack(spacing: Spacing.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.row)
                        .fill(Palette.accentFill)
                    Image(systemName: symbol)
                        .font(Typography.sectionTitle)
                        .foregroundStyle(Palette.onAccent)
                }
                .frame(width: SleepMetrics.hitSide, height: SleepMetrics.hitSide)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(title)
                        .font(Typography.body.weight(.semibold))
                        .foregroundStyle(Palette.primaryText)
                    Text(subtitle)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: Spacing.s)
                Image(systemName: "chevron.right")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, minHeight: SleepMetrics.hitSide, alignment: .leading)
            .background(Palette.background)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card))
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityIdentifier(identifier)
    }
}

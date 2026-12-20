import SwiftUI
import JZCore
import JZUI

/// 测试包「UI 调参」三块：封面态 / 歌词态 / 全局（底栏·迷你条·列表行）。
enum TuningScreenMode: String, CaseIterable, Identifiable {
    case cover
    case lyrics
    case chrome

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cover: return "封面"
        case .lyrics: return "歌词"
        case .chrome: return "全局"
        }
    }
}

/// 覆盖在真实播放页上的调参面板（仅 `JZ_UI_TUNING` 编译；正式包无入口）。
/// 老板在这里调 → 值直接写 `UITuningStore` → 真实播放页/底栏/迷你条/列表行实时重绘；
/// 每次改动 0.35s 防抖自动写 `Documents/ui-tuning.json`；「完成」立即写盘。
struct PlayerTuningOverlay: View {
    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Binding var showsLyrics: Bool
    let model: PlayerModel
    let favorites: FavoriteModel

    @State private var mode: TuningScreenMode
    @State private var collapsed = false

    init(showsLyrics: Binding<Bool>, model: PlayerModel, favorites: FavoriteModel) {
        self._showsLyrics = showsLyrics
        self.model = model
        self.favorites = favorites
        self._mode = State(initialValue: showsLyrics.wrappedValue ? .lyrics : .cover)
    }

    var body: some View {
        if let store = tuning {
            ZStack(alignment: .bottom) {
                if collapsed {
                    collapsedBar(store: store)
                } else {
                    TuningPanel(store: store, mode: $mode, collapsed: $collapsed,
                                model: model, favorites: favorites)
                }
            }
            .onChange(of: mode) { _, next in
                if next == .lyrics {
                    showsLyrics = true
                } else {
                    showsLyrics = false
                }
            }
        }
    }

    private func collapsedBar(store: UITuningStore) -> some View {
        HStack(spacing: Spacing.s) {
            Button {
                collapsed = false
            } label: {
                Label("继续调参", systemImage: "slider.horizontal.3")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .background(Color.black.opacity(0.82))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tuning.resume")

            Spacer(minLength: 0)

            Button {
                store.saveNow()
                store.setTuning(false)
            } label: {
                Text("完成")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.accentFill)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tuning.done")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.l)
    }
}

/// 调参面板主体：模式切换 + 可滚动参数 + 保存/导出/恢复默认。
struct TuningPanel: View {
    @Bindable var store: UITuningStore
    @Binding var mode: TuningScreenMode
    @Binding var collapsed: Bool
    let model: PlayerModel
    let favorites: FavoriteModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            // 全局：真实组件预览固定在滚动区上方，拖下面滑块时仍能看到行/迷你条/底栏的变化。
            if mode == .chrome {
                ChromeTuningPreview(model: model, favorites: favorites)
                    .padding(.horizontal, Spacing.m)
                    .padding(.top, Spacing.s)
                    .padding(.bottom, Spacing.xs)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    switch mode {
                    case .cover:
                        CoverTuningSections(store: store)
                    case .lyrics:
                        LyricTuningSections(store: store)
                    case .chrome:
                        ChromeTuningSections(store: store)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.m)
            }
            .scrollIndicators(.hidden)
            Divider().overlay(Color.white.opacity(0.12))
            footer
        }
        // 封面/歌词态面板高 340：393×852 上歌名/歌手仍露在面板上方（能边拖边看）；全局加预览略高。
        .frame(maxHeight: mode == .chrome ? 508 : 340)
        .background(Color.black.opacity(0.94))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
        .onChange(of: store.values) { _, _ in
            store.scheduleSave()
        }
        // 容器要可被 XCUITest/VoiceOver 命中（`tuning.panel`），同时保留内部控件为独立元素。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuning.panel")
    }

    /// R6：「恢复默认」只重置当前这一块（封面/歌词/全局），避免在某个模式误触把其它块已调值一起清掉；
    /// 要全部恢复可分别在各模式各点一次（或删 `ui-tuning.json` / 重装）。
    private func resetCurrentMode() {
        switch mode {
        case .cover:
            store.resetPlayer()
        case .lyrics:
            store.resetLyrics()
        case .chrome:
            store.resetChrome()
        }
    }

    private var header: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Image(systemName: "slider.horizontal.3")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
                Text("UI 调参 · 测试版")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .accessibilityIdentifier("tuning.title")
                Spacer(minLength: Spacing.s)
                Button {
                    collapsed = true
                } label: {
                    Image(systemName: "chevron.down")
                        .font(Typography.caption)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("收起调参面板")
                .accessibilityIdentifier("tuning.collapse")
                Button {
                    store.saveNow()
                    store.setTuning(false)
                } label: {
                    Text("完成")
                        .font(Typography.caption.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, 6)
                        .background(Palette.accentFill)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tuning.done")
            }
            HStack(spacing: Spacing.s) {
                ForEach(TuningScreenMode.allCases) { item in
                    Button {
                        mode = item
                    } label: {
                        Text(item.title)
                            .font(Typography.caption.weight(.semibold))
                            .foregroundStyle(mode == item ? Color.white : Color.white.opacity(0.62))
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, 5)
                            .background(mode == item ? Palette.accentFill : Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tuning.mode.\(item.rawValue)")
                }
                Spacer(minLength: 0)
                if let message = store.saveMessage {
                    Text(message)
                        .font(Typography.micro)
                        .foregroundStyle(store.saveFailed ? Color.orange : Color.white.opacity(0.5))
                        .lineLimit(1)
                        .accessibilityIdentifier("tuning.saved")
                }
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.s)
    }

    private var footer: some View {
        HStack(spacing: Spacing.s) {
            Button {
                store.saveNow()
            } label: {
                Label("保存", systemImage: "checkmark")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tuning.save")

            ShareLink(item: store.exportJSON()) {
                Label("导出 JSON", systemImage: "square.and.arrow.up")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
            }
            .accessibilityIdentifier("tuning.export")

            Spacer(minLength: 0)

            Button {
                resetCurrentMode()
            } label: {
                Text("恢复默认")
                    .font(Typography.caption)
                    .foregroundStyle(Color.white.opacity(0.75))
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tuning.reset")
            .accessibilityHint("只重置当前这一块（封面/歌词/全局），其它块保留")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
    }
}

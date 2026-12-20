import SwiftUI
import JZCore
import JZUI

/// 播放页顶栏：左收起 / 中标题（封面态「正在播放」、歌词态「歌词」）/ 右（歌词态）封面 + 调参（仅测试包）+ 更多。
/// 标识：`player.close`、`player.lyrics`（歌词态静态标题）、`player.lyrics.cover`、`player.tuning`（仅 `JZ_UI_TUNING`）、`player.more`。
@MainActor
struct PlayerTopBar: View {
    let showsLyrics: Bool
    let titleSize: Double
    let iconSize: Double
    let onClose: () -> Void
    let onReturnToCover: () -> Void
    let onMore: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?

    var body: some View {
        ZStack {
            title
            HStack(spacing: 0) {
                Button(action: onClose) {
                    icon("chevron.down", weight: .semibold)
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel("收起播放页")
                .accessibilityIdentifier("player.close")

                Spacer(minLength: 0)

                if showsLyrics {
                    Button(action: onReturnToCover) {
                        Text("封面")
                            .font(TuningFont.font(family: .system, size: titleSize,
                                                  weight: .medium, textStyle: .subheadline))
                            .foregroundStyle(Color.white.opacity(PlayerLayout.topBarCoverOpacity))
                            .frame(width: PlayerLayout.tapSide, height: PlayerLayout.tapSide)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityLabel("回到封面")
                    .accessibilityIdentifier("player.lyrics.cover")
                }
                tuningButton
                Button(action: onMore) {
                    icon("ellipsis", weight: .semibold)
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel("更多")
                .accessibilityIdentifier("player.more")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: PlayerLayout.tapSide)
        .padding(.top, PlayerLayout.topBarTopPadding)
    }

    private var title: some View {
        Text(showsLyrics ? "歌词" : "正在播放")
            .font(TuningFont.font(family: .system, size: titleSize,
                                  weight: .medium, textStyle: .subheadline))
            .tracking(2)
            .foregroundStyle(Color.white.opacity(PlayerLayout.topBarTitleOpacity))
            .lineLimit(1)
            .accessibilityIdentifier(showsLyrics ? "player.lyrics" : "player.topTitle")
    }

    /// 调参入口：只在测试包（`JZ_UI_TUNING`）编译且注入了 `UITuningStore` 时出现；正式包无入口。
    @ViewBuilder
    private var tuningButton: some View {
        #if JZ_UI_TUNING
        if UITuningStore.isEnabled, let store = tuning {
            Button {
                store.setTuning(!store.isTuning)
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(TuningFont.font(family: .system, size: iconSize,
                                          weight: .medium, textStyle: .body))
                    .foregroundStyle(Color.white.opacity(store.isTuning ? 1 : 0.82))
                    .frame(width: PlayerLayout.tapSide, height: PlayerLayout.tapSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel("UI 调参")
            .accessibilityIdentifier("player.tuning")
        }
        #else
        EmptyView()
        #endif
    }

    private func icon(_ name: String, weight: TuningFontWeight) -> some View {
        Image(systemName: name)
            .font(TuningFont.font(family: .system, size: iconSize,
                                  weight: weight, textStyle: .body))
            .foregroundStyle(Color.white)
            .frame(width: PlayerLayout.tapSide, height: PlayerLayout.tapSide)
            .contentShape(Rectangle())
    }
}

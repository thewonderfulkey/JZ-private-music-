import SwiftUI
import JZCore
import JZUI

/// 更多菜单（U47/U68）：保留自绘 sheet、全部 `sheet.more.*` 标识与 onDismiss→runPending 转场。
/// 标题固定、菜单项可滚：心动模式 6 项在 medium detent 下完整可见/可点，小屏或大字号可滚。
@MainActor
struct MoreMenu: View {
    private let model: PlayerModel
    private let onArtist: (String) -> Void
    private let onRetryResolve: () -> Void
    private let onDownload: () -> Void
    private let onSource: () -> Void
    private let onDislike: () -> Void

    @Environment(\.dismiss) private var dismiss

    init(model: PlayerModel,
         onArtist: @escaping (String) -> Void,
         onRetryResolve: @escaping () -> Void,
         onDownload: @escaping () -> Void,
         onSource: @escaping () -> Void,
         onDislike: @escaping () -> Void = {}) {
        self.model = model
        self.onArtist = onArtist
        self.onRetryResolve = onRetryResolve
        self.onDownload = onDownload
        self.onSource = onSource
        self.onDislike = onDislike
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.s)
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ShareLink(item: model.shareText) {
                        menuLabel(symbol: "square.and.arrow.up", title: "分享")
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("sheet.more.share")

                    Button {
                        onDownload()
                    } label: {
                        menuLabel(symbol: "arrow.down.circle", title: "下载")
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("sheet.more.download")

                    Button {
                        onSource()
                    } label: {
                        menuLabel(symbol: "waveform", title: "音源详情")
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("sheet.more.source")

                    Button {
                        guard let keyword = model.artistKeyword else { return }
                        onArtist(keyword)
                    } label: {
                        menuLabel(symbol: "person.crop.circle", title: "查看歌手")
                    }
                    .buttonStyle(.jzPress)
                    .disabled(model.artistKeyword == nil)
                    .accessibilityIdentifier("sheet.more.artist")

                    Button {
                        dismiss()
                        onRetryResolve()
                    } label: {
                        menuLabel(symbol: "arrow.clockwise", title: "重新解析")
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("sheet.more.retry")

                    // FR-PLAY-017：不感兴趣只在心动模式（且当前有曲）出现；其余模式菜单保持原样。
                    if model.mode == .heartbeat, model.current != nil {
                        Button(role: .destructive) {
                            dismiss()
                            onDislike()
                        } label: {
                            menuLabel(symbol: "hand.thumbsdown",
                                      title: HeartbeatCopy.moreMenuDislike)
                        }
                        .buttonStyle(.jzPress)
                        .accessibilityIdentifier("sheet.more.dislike")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.s)
                .padding(.bottom, Spacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("更多")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.more")
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.more.close")
        }
    }

    private func menuLabel(symbol: String, title: String) -> some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(Typography.body)
                .foregroundStyle(Palette.accent)
                .frame(width: MoreMetrics.iconSide, height: MoreMetrics.iconSide)
            Text(title)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .padding(.vertical, Spacing.xs)
    }
}

private enum MoreMetrics {
    static let iconSide: CGFloat = 28
}

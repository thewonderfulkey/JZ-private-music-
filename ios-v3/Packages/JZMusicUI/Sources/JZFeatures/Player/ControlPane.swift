import SwiftUI
import JZCore
import JZUI

@MainActor
struct ControlPane: View {
    private let model: PlayerModel

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        HStack(spacing: Spacing.xl) {
            modeButton
            previousButton
            playButton
            nextButton
        }
        .frame(maxWidth: .infinity)
    }

    private var modeButton: some View {
        Button {
            Task { await model.cycleMode() }
        } label: {
            Image(systemName: model.mode.symbolName)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .frame(width: ControlMetrics.hitSide, height: ControlMetrics.hitSide)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("播放模式：\(model.mode.displayName)")
        .accessibilityIdentifier("player.mode")
    }

    private var previousButton: some View {
        Button {
            Task { await model.previous() }
        } label: {
            Image(systemName: "backward.end.fill")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .frame(width: ControlMetrics.hitSide, height: ControlMetrics.hitSide)
        }
        .buttonStyle(.plain)
        .disabled(!model.hasPrevious)
        .accessibilityLabel("上一首")
        .accessibilityIdentifier("player.prev")
    }

    private var playButton: some View {
        Button {
            Task { await model.toggle() }
        } label: {
            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                .font(Typography.title)
                .foregroundStyle(Palette.accent)
                .frame(width: ControlMetrics.playSide, height: ControlMetrics.playSide)
                .background(Palette.surface)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player.playpause")
    }

    private var nextButton: some View {
        Button {
            Task { await model.next() }
        } label: {
            Image(systemName: "forward.end.fill")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .frame(width: ControlMetrics.hitSide, height: ControlMetrics.hitSide)
        }
        .buttonStyle(.plain)
        .disabled(!model.hasNext)
        .accessibilityLabel("下一首")
        .accessibilityIdentifier("player.next")
    }
}

private enum ControlMetrics {
    static let hitSide: CGFloat = 44
    static let playSide: CGFloat = 56
}

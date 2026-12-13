import SwiftUI
import JZCore
import JZUI

@MainActor
struct QueueSheet: View {
    private let model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                ForEach(Array(model.queue.enumerated()), id: \.offset) { index, track in
                    row(index: index, track: track)
                }
            }
            .listStyle(.plain)
            .jzListBackground()
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("播放列表")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.queue")
            Text(originText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sheet.queue.close")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    private func row(index: Int, track: DisplayedTrack) -> some View {
        let isCurrent = index == model.currentIndex
        return Button {
            Task {
                await model.playRow(at: index)
                dismiss()
            }
        } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(track.title)
                        .font(Typography.body)
                        .foregroundStyle(isCurrent ? Palette.accent : Palette.primaryText)
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, Spacing.xs)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sheet.queue.row.\(index)")
    }

    private var originText: String {
        guard let origin = model.state.queue?.origin else { return "" }
        return Self.originLabel(origin)
    }

    private static func originLabel(_ origin: QueueOrigin) -> String {
        switch origin {
        case .search: return "来自搜索"
        case .chart: return "来自榜单"
        case .playlist: return "来自歌单"
        case .artist: return "来自歌手"
        case .album: return "来自专辑"
        case .favorites: return "来自收藏"
        case .recent: return "来自最近播放"
        case .downloads: return "来自下载"
        case .myPlaylists: return "来自我的歌单"
        case .discover: return "来自发现"
        case .recognize: return "来自识曲"
        case .heartbeat: return "来自心动"
        case .restore: return "来自断点续播"
        case .unknown: return "来源未知"
        }
    }
}

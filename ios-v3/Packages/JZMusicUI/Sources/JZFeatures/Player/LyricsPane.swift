import Foundation
import SwiftUI
import JZCore
import JZUI

@MainActor
struct LyricsPane: View {
    private let model: PlayerModel
    private let onReturnToCover: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var manual = false

    init(model: PlayerModel, onReturnToCover: @escaping () -> Void) {
        self.model = model
        self.onReturnToCover = onReturnToCover
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            header
            bodyContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            toolbar
            sourceLine
        }
        .padding(.top, Spacing.s)
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("歌词")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("player.lyrics")
            Spacer(minLength: 0)
            Button {
                onReturnToCover()
            } label: {
                Text("封面")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("player.lyrics.cover")
        }
    }

    @ViewBuilder
    private var bodyContent: some View {
        switch model.lyricsPhase {
        case .idle, .loading:
            loadingView
        case .loaded:
            if model.lyricLines.isEmpty {
                placeholder(message: FailureCopy.noLyrics,
                            identifier: "player.lyrics.empty")
            } else {
                lyricsList
            }
        case .empty(let reason):
            placeholder(message: FailureCopy.lyricsEmpty(reason),
                        identifier: "player.lyrics.empty")
        case .failed(let failure):
            placeholder(message: FailureCopy.message(for: failure),
                        identifier: "player.lyrics.failed")
        }
    }

    private var loadingView: some View {
        VStack(spacing: Spacing.s) {
            ProgressView()
            Text(FailureCopy.lyricsLoading)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("player.lyrics.loading")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func placeholder(message: String, identifier: String) -> some View {
        VStack(spacing: Spacing.m) {
            Text(message)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(identifier)
            retryButton
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var retryButton: some View {
        Button {
            Task { await model.retryLyrics() }
        } label: {
            Text(FailureCopy.retry)
                .font(Typography.body)
        }
        .buttonStyle(.borderedProminent)
        .tint(Palette.accent)
        .accessibilityIdentifier("player.lyrics.retry")
    }

    private var lyricsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.m) {
                    ForEach(Array(model.lyricLines.enumerated()), id: \.offset) { index, line in
                        row(index: index, line: line)
                            .id(index)
                    }
                }
                .padding(.vertical, Spacing.l)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: LyricMetrics.dragDistance)
                    .onChanged { _ in manual = true }
            )
            .onChange(of: model.currentLyricIndex) { _, index in
                autoScroll(proxy: proxy, index: index)
            }
            .onChange(of: model.lyricLines.count) { _, _ in
                autoScroll(proxy: proxy, index: model.currentLyricIndex)
            }
            .overlay(alignment: .bottomTrailing) {
                if manual, let index = model.currentLyricIndex {
                    backButton(proxy: proxy, index: index)
                }
            }
        }
    }

    private func row(index: Int, line: LyricLine) -> some View {
        let isCurrent = index == model.currentLyricIndex
        return Button {
            manual = true
            Task { await model.seek(to: line.start) }
        } label: {
            lineText(line, index: index)
                .font(lineFont)
                .fontWeight(isCurrent ? .bold : .regular)
                .foregroundStyle(isCurrent ? Palette.accent : Palette.secondaryText)
                .opacity(isCurrent ? 1 : LyricMetrics.idleOpacity)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("player.lyricLine.\(index)")
    }

    private func lineText(_ line: LyricLine, index: Int) -> Text {
        guard index == model.currentLyricIndex, line.hasWordLevel else {
            return Text(line.text)
        }
        let target = milliseconds(fromTimeInterval: model.state.position) + model.offsetMs
        var text = Text("")
        for word in line.words {
            let played = word.endMs <= target
            text = text + Text(word.text)
                .foregroundColor(played ? Palette.accent : Palette.primaryText)
        }
        return text
    }

    private var lineFont: Font {
        switch model.fontChoice {
        case .system: return LyricType.standard
        case .large: return LyricType.large
        case .extraLarge: return LyricType.extraLarge
        }
    }

    private func backButton(proxy: ScrollViewProxy, index: Int) -> some View {
        Button {
            manual = false
            if reduceMotion {
                proxy.scrollTo(index, anchor: .center)
            } else {
                withAnimation(.easeInOut) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "arrow.down.to.line")
                Text("回到当前")
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(Spacing.m)
        .accessibilityIdentifier("player.lyrics.back")
    }

    private func autoScroll(proxy: ScrollViewProxy, index: Int?) {
        guard !manual, let index else { return }
        if reduceMotion {
            proxy.scrollTo(index, anchor: .center)
        } else {
            withAnimation(.easeInOut) {
                proxy.scrollTo(index, anchor: .center)
            }
        }
    }

    private var toolbar: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.m) {
                offsetButton(symbol: "minus.circle",
                             label: "歌词慢一点",
                             delta: -LyricMetrics.offsetStep,
                             identifier: "player.lyrics.offsetMinus")
                Text(offsetLabel)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("player.lyrics.offset")
                offsetButton(symbol: "plus.circle",
                             label: "歌词快一点",
                             delta: LyricMetrics.offsetStep,
                             identifier: "player.lyrics.offsetPlus")
                Button {
                    Task { await model.resetOffset() }
                } label: {
                    Text("归零")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.lyrics.offsetReset")
                Spacer(minLength: 0)
                Button {
                    model.cycleFont()
                } label: {
                    Text("字号 · \(model.fontChoice.label)")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.lyrics.font")
            }
        }
    }

    private func offsetButton(symbol: String, label: String, delta: Int,
                              identifier: String) -> some View {
        Button {
            Task { await model.adjustOffset(by: delta) }
        } label: {
            Image(systemName: symbol)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .frame(width: LyricMetrics.hitSide, height: LyricMetrics.hitSide)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private var offsetLabel: String {
        if model.offsetMs == 0 {
            return "偏移 0ms"
        }
        let sign = model.offsetMs > 0 ? "+" : ""
        return "偏移 \(sign)\(model.offsetMs)ms"
    }

    @ViewBuilder
    private var sourceLine: some View {
        if let document = model.lyricsDocument {
            Text(sourceText(document))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("player.lyrics.source")
        }
    }

    private func sourceText(_ document: LyricsDocument) -> String {
        var text = "来源：\(sourceName(document.source))"
        if document.hasWordLevel {
            text += " · 逐字"
        }
        if let alignment = document.alignment, alignment.isApplied {
            text += " · 已对齐 " + String(format: "×%.2f", alignment.ratio)
        }
        return text
    }

    private func sourceName(_ source: LyricsSourceID) -> String {
        switch source.rawValue {
        case "kuwo": return "酷我"
        case "netease": return "网易"
        case "qq": return "QQ"
        case "kugou": return "酷狗"
        case "lrclib": return "LRCLIB"
        case "demo": return "演示"
        default: return source.rawValue
        }
    }
}

private enum LyricMetrics {
    static let dragDistance: CGFloat = 8
    static let hitSide: CGFloat = 40
    static let offsetStep = 100
    static let idleOpacity: Double = 0.6
}

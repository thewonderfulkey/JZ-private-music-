import Foundation
import SwiftUI
import JZCore
import JZUI

/// 播放页歌词态（C8 / P10-A）：meta 行（歌名 + N 行·来源 + 逐字/已对齐）+ 偏移三粒（±200ms，夹 ±2000ms）+
/// 字号三档循环 + 「回到当前」；歌词居中由 `LyricsList` / `LyricLineRow` 渲染；空/加载/失败 + 重试保留既有标识。
/// 顶栏「歌词」/「封面」在 `PlayerTopBar`（`player.lyrics` / `player.lyrics.cover`）。
@MainActor
struct LyricsPane: View {
    private let model: PlayerModel
    private let genre: GenreModel
    private let onReturnToCover: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?

    init(model: PlayerModel, genre: GenreModel, onReturnToCover: @escaping () -> Void) {
        self.model = model
        self.genre = genre
        self.onReturnToCover = onReturnToCover
    }

    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    /// T94：曲风标签（唯一 GenreStore）声明为「纯音乐」；有可信词时仍以词为准。
    private var instrumentalDeclared: Bool {
        if case .loaded = model.lyricsPhase { return false }
        guard let track = model.current else { return false }
        return LyricsPolicy.isInstrumental(title: track.title, album: track.album,
                                           genreTags: genre.tags)
    }

    private var instrumentalEmpty: Bool {
        if case .empty(.instrumental) = model.lyricsPhase { return true }
        return instrumentalDeclared
    }

    var body: some View {
        VStack(spacing: 0) {
            metaRow
                .padding(.horizontal, CGFloat(l.horizontalPadding))
                .padding(.top, Spacing.s)
            offsetRow
                .padding(.horizontal, CGFloat(l.horizontalPadding))
                .padding(.top, Spacing.s)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, Spacing.s)
        }
    }

    // MARK: - meta 行：歌名 + N 行·来源 + 逐字/已对齐 + 偏移文本

    private var metaRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(model.current?.title ?? "")
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .accessibilityIdentifier("player.title")
            Text(metaText)
                .font(TuningFont.font(family: .system, size: l.metaFontSize,
                                      weight: .regular, textStyle: .footnote))
                .foregroundStyle(Color.white.opacity(PlayerLayout.lyricMetaOpacity))
                .lineLimit(1)
                .layoutPriority(1)
                .accessibilityIdentifier("player.lyrics.source")
            Spacer(minLength: Spacing.xs)
            Text(offsetLabel)
                .font(TuningFont.font(family: .system, size: l.metaFontSize,
                                      weight: .regular, textStyle: .footnote)
                    .monospacedDigit())
                .foregroundStyle(Color.white.opacity(PlayerLayout.lyricOffsetOpacity))
                .lineLimit(1)
                .layoutPriority(2)
                .accessibilityIdentifier("player.lyrics.offset")
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onReturnToCover() }
    }

    private var metaText: String {
        if let document = model.lyricsDocument {
            return sourceText(document)
        }
        switch model.lyricsPhase {
        case .idle, .loading: return "正在取歌词…"
        case .loaded, .empty, .failed: return instrumentalEmpty ? "纯音乐" : "还没取到歌词"
        }
    }

    private func sourceText(_ document: LyricsDocument) -> String {
        var text = "\(document.lines.count) 行 · \(sourceName(document.source))"
        if document.hasWordLevel { text += " · 逐字" }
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
        case "local": return "本地"
        case "demo": return "演示"
        default: return source.rawValue
        }
    }

    private var offsetLabel: String {
        if model.offsetMs == 0 { return "偏移 0ms" }
        let sign = model.offsetMs > 0 ? "+" : ""
        return "偏移 \(sign)\(model.offsetMs)ms"
    }

    // MARK: - 偏移三粒（慢一点 / 归零 / 快一点）+ 字号三档

    private var offsetRow: some View {
        HStack(spacing: Spacing.s) {
            offsetPill(title: "慢一点",
                       delta: -MotionPolicies.lyricOffsetStepMs,
                       identifier: "player.lyrics.offsetMinus")
            offsetPill(title: "归零",
                       delta: nil,
                       identifier: "player.lyrics.offsetReset")
            offsetPill(title: "快一点",
                       delta: MotionPolicies.lyricOffsetStepMs,
                       identifier: "player.lyrics.offsetPlus")
            fontButton
        }
    }

    private func offsetPill(title: String, delta: Int?, identifier: String) -> some View {
        Button {
            if let delta {
                Task { await model.adjustOffset(by: delta) }
            } else {
                Task { await model.resetOffset() }
            }
        } label: {
            Text(title)
                .font(TuningFont.font(family: .system, size: l.metaFontSize,
                                      weight: .semibold, textStyle: .footnote))
                .foregroundStyle(Color.white.opacity(PlayerLayout.lyricPillTextOpacity))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: CGFloat(l.offsetButtonHeight))
                .background(Capsule().fill(Color.white.opacity(PlayerLayout.lyricPillFillOpacity)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(PlayerLayout.lyricPillStrokeOpacity),
                                                lineWidth: 0.5))
                .frame(height: PlayerLayout.tapSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }

    /// 字号按钮：可见文案与 AX label 都必须是「字号 · \(model.fontChoice.label)」（设置页 ↔ 播放页单一真源用例）。
    private var fontButton: some View {
        Button {
            model.cycleFont()
        } label: {
            Text("字号 · \(model.fontChoice.label)")
                .font(TuningFont.font(family: .system, size: l.metaFontSize,
                                      weight: .medium, textStyle: .footnote))
                .foregroundStyle(Color.white.opacity(0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minHeight: PlayerLayout.tapSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .layoutPriority(1)
        .accessibilityIdentifier("player.lyrics.font")
    }

    // MARK: - 歌词主体：加载 / 空 / 失败 / 居中列表

    @ViewBuilder
    private var content: some View {
        switch model.lyricsPhase {
        case .idle, .loading:
            loadingView
        case .loaded:
            if model.lyricLines.isEmpty {
                placeholder(message: FailureCopy.noLyrics,
                            identifier: "player.lyrics.empty")
            } else {
                LyricsList(model: model, onReturnToCover: onReturnToCover)
            }
        case .empty(let reason):
            if reason == .instrumental || instrumentalEmpty {
                instrumentalPlaceholder()
            } else {
                placeholder(message: FailureCopy.lyricsEmpty(reason),
                            identifier: "player.lyrics.empty")
            }
        case .failed(let failure):
            if instrumentalEmpty {
                instrumentalPlaceholder()
            } else {
                placeholder(message: FailureCopy.message(for: failure),
                            identifier: "player.lyrics.failed")
            }
        }
    }

    /// T97：纯音乐空态只保留一行文案（不带留言框图标、不带重试）。
    private func instrumentalPlaceholder() -> some View {
        placeholder(message: FailureCopy.lyricsEmpty(.instrumental),
                    identifier: "player.lyrics.empty",
                    showsRetry: false,
                    showsIcon: false)
    }

    private var loadingView: some View {
        VStack(spacing: Spacing.s) {
            ProgressView()
                .tint(Color.white.opacity(0.82))
            Text(FailureCopy.lyricsLoading)
                .font(Typography.caption)
                .foregroundStyle(Color.white.opacity(0.6))
                .accessibilityIdentifier("player.lyrics.loading")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onReturnToCover() }
    }

    private func placeholder(message: String, identifier: String,
                             showsRetry: Bool = true,
                             showsIcon: Bool = true) -> some View {
        VStack(spacing: Spacing.m) {
            if showsIcon {
                Image(systemName: "quote.bubble")
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Color.white.opacity(0.5))
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(Typography.body)
                .foregroundStyle(Color.white.opacity(0.82))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(identifier)
            if showsRetry {
                Button {
                    Task { await model.retryLyrics() }
                } label: {
                    Text(FailureCopy.retry)
                        .font(Typography.body)
                }
                .jzPrimaryButton()
                .accessibilityIdentifier("player.lyrics.retry")
            }
        }
        .padding(.horizontal, CGFloat(l.horizontalPadding))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { onReturnToCover() }
    }
}

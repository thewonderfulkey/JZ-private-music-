import Foundation
import SwiftUI
import JZCore
import JZUI

/// 居中歌词滚动区（C8 / P10-A）：
/// - `ScrollViewReader + ScrollView + LazyVStack(spacing: 16)`；每行整行可点（`player.lyricLine.N`，seek 由行内回调触发）；
/// - 自动跟随：`manual == false` 时 `currentLyricIndex` 变化 → 居中滚到当前行（Reduce Motion 无动画）；
/// - 手动浏览：拖动或点行置 `manual = true` 并重置 `autoReturnSeconds` 定时；到点自动回当前并隐藏「回到当前」；
/// - 左上/下渐隐（12%），上下留白让任意一行都能居中；「回到当前」`player.lyrics.back`。
@MainActor
struct LyricsList: View {
    private let model: PlayerModel
    /// P7：双击歌词空白背景 = 回封面（旧版 `LyricsPane` 的 `Color.clear.contentShape + onTapGesture(count: 2)`）。
    private let onReturnToCover: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var manual = false
    @State private var autoReturnTask: Task<Void, Never>?

    init(model: PlayerModel, onReturnToCover: @escaping () -> Void = {}) {
        self.model = model
        self.onReturnToCover = onReturnToCover
    }

    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    lyricScroll(proxy: proxy, viewportHeight: geo.size.height)
                    if manual {
                        backButton(proxy: proxy)
                            .padding(.bottom, PlayerLayout.lyricBackBottomPadding)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: MotionPolicies.coverFadeSeconds),
                           value: manual)
                .task(id: model.lyricLines.count) {
                    await initialScroll(proxy: proxy)
                }
                .onChange(of: model.currentLyricIndex) { _, index in
                    guard !manual else { return }
                    scroll(proxy: proxy, to: index, animated: !reduceMotion)
                }
                .onChange(of: model.current?.id) { _, _ in
                    resetBrowse()
                }
                .onDisappear {
                    cancelAutoReturn()
                }
            }
        }
        .offset(y: CGFloat(l.centerOffset))
    }

    // MARK: - 滚动区

    private func lyricScroll(proxy: ScrollViewProxy, viewportHeight: CGFloat) -> some View {
        let verticalPad = max(PlayerLayout.lyricMinVerticalPad,
                              viewportHeight * PlayerLayout.lyricCenterRatio)
        return ScrollView(.vertical) {
            LazyVStack(spacing: PlayerLayout.lyricRowSpacing) {
                ForEach(Array(model.lyricLines.enumerated()), id: \.offset) { index, line in
                    LyricLineRow(model: model,
                                 index: index,
                                 line: line,
                                 isCurrent: index == model.currentLyricIndex,
                                 lineCount: model.lyricLines.count,
                                 onTap: { tapLine(index, line, proxy: proxy) })
                        .id(index)
                }
            }
            .padding(.horizontal, CGFloat(l.horizontalPadding))
            .padding(.vertical, verticalPad)
            .frame(maxWidth: .infinity)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { onReturnToCover() }
            )
        }
        .scrollIndicators(.hidden)
        .mask(lyricFade)
        .simultaneousGesture(browseGesture(proxy: proxy))
    }

    private var lyricFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: PlayerLayout.lyricFadeStart),
                .init(color: .black, location: PlayerLayout.lyricFadeEnd),
                .init(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom)
    }

    // MARK: - 手动浏览 / 自动回当前

    private func browseGesture(proxy: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: PlayerLayout.lyricDragDistance)
            .onChanged { _ in
                if !manual { manual = true }
                cancelAutoReturn()
            }
            .onEnded { _ in
                scheduleAutoReturn(proxy: proxy)
            }
    }

    private func tapLine(_ index: Int, _ line: LyricLine, proxy: ScrollViewProxy) {
        manual = true
        Haptics.lyricSeek()
        scheduleAutoReturn(proxy: proxy)
        Task { await model.seek(to: line.start) }
    }

    private func scheduleAutoReturn(proxy: ScrollViewProxy) {
        cancelAutoReturn()
        let dwell = max(0, l.autoReturnSeconds)
        autoReturnTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(dwell * 1_000_000_000))
            guard !Task.isCancelled else { return }
            manual = false
            scrollToCurrent(proxy: proxy, animated: !reduceMotion)
        }
    }

    private func cancelAutoReturn() {
        autoReturnTask?.cancel()
        autoReturnTask = nil
    }

    private func resetBrowse() {
        manual = false
        cancelAutoReturn()
    }

    private func backButton(proxy: ScrollViewProxy) -> some View {
        Button {
            manual = false
            cancelAutoReturn()
            scrollToCurrent(proxy: proxy, animated: !reduceMotion)
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "arrow.down.to.line")
                    .font(Typography.caption)
                Text("回到当前")
                    .font(Typography.caption.weight(.semibold))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("回到当前")
        .accessibilityIdentifier("player.lyrics.back")
    }

    // MARK: - 滚动动作

    /// 初次出现 / 歌词载入后：等一帧布局落定再居中到当前行（`task(id: lyricLines.count)` 触发；不打断手动浏览）。
    private func initialScroll(proxy: ScrollViewProxy) async {
        guard !manual else { return }
        await Task.yield()
        try? await Task.sleep(nanoseconds: PlayerLayout.initialScrollSettleNanos)
        guard !Task.isCancelled, !manual else { return }
        scrollToCurrent(proxy: proxy, animated: false)
    }

    private func scroll(proxy: ScrollViewProxy, to index: Int?, animated: Bool) {
        guard let index else { return }
        if animated && !reduceMotion {
            withAnimation(.easeInOut(duration: MotionPolicies.lyricFastScrollSeconds)) {
                proxy.scrollTo(index, anchor: .center)
            }
        } else {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    private func scrollToCurrent(proxy: ScrollViewProxy, animated: Bool) {
        scroll(proxy: proxy, to: model.currentLyricIndex, animated: animated)
    }
}

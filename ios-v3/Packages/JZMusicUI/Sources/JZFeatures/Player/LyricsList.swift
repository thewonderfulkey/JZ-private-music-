import Foundation
import SwiftUI
import JZCore
import JZUI

/// 居中歌词滚动区（C8 / P10-A）：
/// - `ScrollViewReader + ScrollView + LazyVStack(spacing: 16)`；行命中区只认文字（`player.lyricLine.N`），
///   聚焦行高亮并显示时间（`player.lyricTime.N`）；
/// - 自动跟随：`manual == false` 时 `currentLyricIndex` 变化 → 居中滚到当前行（Reduce Motion 无动画），不聚焦；
/// - 手动浏览：拖动置 `manual = true`，停稳后取居中行作 focused；点非 focused 行先聚焦（不 seek），
///   点 focused 行才 seek；滚动结束后冷却窗口内的触摸视为「刹车」；停留 `autoReturnSeconds` 自动回当前；
/// - seek（进度条 / 歌词行）由 `PlayerModel.seekRevision` 触发，退出预览并滚回当前行；
/// - 空白区域双击回封面（单击空白不退出）；上/下渐隐、上下留白让任意一行都能居中；「回到当前」`player.lyrics.back`。
@MainActor
struct LyricsList: View {
    private let model: PlayerModel
    /// P7：歌词空白背景双击 = 回封面（单击不退出；保留 `PlayerScreen` 背景双击）。
    private let onReturnToCover: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var manual = false
    @State private var focusedIndex: Int?
    @State private var centeredIndex: Int?
    @State private var isDragging = false
    /// seek 切回自动跟随时，若手指还在旧滚动会话里，忽略该手势剩余回调，避免又把 manual 置回 true。
    @State private var ignoreGesture = false
    /// 只有「用户滚动」这一段会话里才允许按居中行自动改 focused；
    /// 点选某行后页面重排（时间行插入）引起的偏好变化不得覆盖用户选择。
    @State private var selectingByScroll = false
    @State private var autoReturnTask: Task<Void, Never>?
    @State private var focusSettleTask: Task<Void, Never>?
    @State private var lastScrollEnd = Date.distantPast

    init(model: PlayerModel, onReturnToCover: @escaping () -> Void = {}) {
        self.model = model
        self.onReturnToCover = onReturnToCover
    }

    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    /// 邻近缩放焦点：手动浏览时取滚动居中行（未落定则聚焦行，再退回播放行）；自动跟随恒为播放行。
    /// 只读现有状态，不新增每帧 State。`currentLyricIndex` 本身可为 nil（无歌词/刚切歌）。
    private var proximityFocusIndex: Int? {
        if manual {
            return centeredIndex ?? focusedIndex ?? model.currentLyricIndex
        }
        return model.currentLyricIndex
    }

    /// 行内白底归属：自动跟随 = 当前播放行；手动浏览 = nil（改为屏幕中央固定白底）。
    private var rowHighlightIndex: Int? {
        LyricsHighlightPolicy.rowHighlightIndex(manual: manual,
                                                current: model.currentLyricIndex)
    }

    /// 中央固定白底当前歌词字号（与 `LyricLineRow.currentFontSize` 同一调参源）。
    private var centerPlateFontSize: CGFloat {
        switch model.fontChoice {
        case .system: return CGFloat(l.fontSize)
        case .large: return CGFloat(l.largeFontSize)
        case .extraLarge: return CGFloat(l.extraLargeFontSize)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let focusCenterY = geo.size.height / 2 - CGFloat(l.centerOffset)
            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    blankTapLayer
                    if LyricsHighlightPolicy.showsCenterPlate(manual: manual) {
                        lyricCenterPlate(viewportWidth: geo.size.width)
                            .position(x: geo.size.width / 2, y: focusCenterY)
                            .transition(.opacity)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    lyricScroll(proxy: proxy, viewportHeight: geo.size.height)
                    if manual {
                        backButton(proxy: proxy)
                            .padding(.bottom, PlayerLayout.lyricBackBottomPadding)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .coordinateSpace(name: PlayerLayout.lyricViewportCoordinateSpace)
                .animation(reduceMotion ? nil : .easeInOut(duration: MotionPolicies.coverFadeSeconds),
                           value: manual)
                .onPreferenceChange(LyricRowCenterPreferenceKey.self) { centers in
                    let nearest = centers.min {
                        abs($0.value - focusCenterY) < abs($1.value - focusCenterY)
                    }?.key
                    Task { @MainActor in
                        applyCenteredIndex(nearest)
                    }
                }
                .task(id: model.lyricLines.count) {
                    await initialScroll(proxy: proxy)
                }
                .onChange(of: model.isScrubbing) { _, scrubbing in
                    if scrubbing {
                        resetBrowse()
                        scrollToCurrent(proxy: proxy, animated: false)
                    }
                }
                .onChange(of: model.currentLyricIndex) { _, index in
                    guard !manual else { return }
                    focusedIndex = nil
                    scroll(proxy: proxy, to: index,
                           animated: !reduceMotion && !model.isScrubbing)
                }
                .onChange(of: model.current?.id) { _, _ in
                    resetBrowse()
                }
                .onChange(of: model.seekRevision) { _, _ in
                    resetBrowse()
                    scrollToCurrent(proxy: proxy, animated: !reduceMotion)
                }
                .onChange(of: model.lyricLines.count) { _, count in
                    if let focus = focusedIndex, focus >= count { focusedIndex = nil }
                    if let centered = centeredIndex, centered >= count { centeredIndex = nil }
                }
                .onDisappear {
                    cancelAutoReturn()
                    cancelFocusSettle()
                }
            }
        }
        .offset(y: CGFloat(l.centerOffset))
    }

    // MARK: - 滚动区

    private func lyricScroll(proxy: ScrollViewProxy, viewportHeight: CGFloat) -> some View {
        let verticalPad = max(PlayerLayout.lyricMinVerticalPad,
                              viewportHeight * PlayerLayout.lyricCenterRatio)
        let visualFocus = proximityFocusIndex
        let highlighted = rowHighlightIndex
        return ScrollView(.vertical) {
            LazyVStack(spacing: PlayerLayout.lyricRowSpacing) {
                ForEach(Array(model.lyricLines.enumerated()), id: \.offset) { index, line in
                    LyricLineRow(model: model,
                                 index: index,
                                 line: line,
                                 isCurrent: index == model.currentLyricIndex,
                                 isFocused: isFocused(index),
                                 isHighlighted: index == highlighted,
                                 focusDistance: visualFocus.map {
                                     min(abs(index - $0), PlayerLayout.lyricFocusDistanceCap)
                                 } ?? PlayerLayout.lyricFocusDistanceCap,
                                 lineCount: model.lyricLines.count,
                                 onTap: { tapLine(index, line, proxy: proxy) })
                        .id(index)
                }
            }
            .padding(.horizontal, CGFloat(l.horizontalPadding))
            .padding(.vertical, verticalPad)
            .frame(maxWidth: .infinity)
            .frame(minHeight: viewportHeight, alignment: .top)
            .background(lyricBlankTapArea)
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

    /// 手动浏览时的屏幕中央固定白底（不跟随行、不随居中行切换；用与当前行同一不透明度令牌）。
    private func lyricCenterPlate(viewportWidth: CGFloat) -> some View {
        let sidePad = CGFloat(l.horizontalPadding) * 2 + 8
        let plateWidth = max(0, min(viewportWidth - sidePad, 330))
        let plateHeight = centerPlateFontSize * PlayerLayout.lyricLineHeightFactor + 20
        return RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
            .fill(Color.white.opacity(PlayerLayout.lyricHighlightFillOpacity))
            .frame(width: plateWidth, height: plateHeight)
    }

    // MARK: - 空白区回封面

    /// 遮罩外的整块兜底（渐隐区/边距/行间距）；点空白双击回封面（单击不退出），纵向拖动仍归 ScrollView。
    private var blankTapLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { tapBlankArea() }
            .accessibilityHidden(true)
    }

    private var lyricBlankTapArea: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { tapBlankArea() }
            .accessibilityHidden(true)
    }

    private var isTapCoolingDown: Bool {
        Date().timeIntervalSince(lastScrollEnd) < MotionPolicies.lyricTapCooldownAfterScrollSeconds
    }

    private func tapBlankArea() {
        guard !isTapCoolingDown else { return }
        onReturnToCover()
    }

    // MARK: - 手动浏览 / 聚焦预览 / 自动回当前

    private func isFocused(_ index: Int) -> Bool {
        focusedIndex == index
    }

    private func browseGesture(proxy: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: PlayerLayout.lyricDragDistance)
            .onChanged { _ in
                guard !ignoreGesture else { return }
                isDragging = true
                selectingByScroll = true
                if !manual { manual = true }
                focusedIndex = nil
                cancelAutoReturn()
                cancelFocusSettle()
            }
            .onEnded { _ in
                if ignoreGesture {
                    ignoreGesture = false
                    isDragging = false
                    lastScrollEnd = Date()
                    if !manual {
                        scrollToCurrent(proxy: proxy, animated: !reduceMotion)
                    }
                    return
                }
                isDragging = false
                lastScrollEnd = Date()
                scheduleFocusSettle()
                scheduleAutoReturn(proxy: proxy)
            }
    }

    /// 用当前已载入状态更新滚动坐标（拖动中继续滚动只更新 `centeredIndex`）。
    private func applyCenteredIndex(_ index: Int?) {
        guard centeredIndex != index else { return }
        centeredIndex = index
        if manual && !isDragging && selectingByScroll {
            scheduleFocusSettle()
        }
    }

    /// 拖动 / 惯性滚动停稳后，把离中心最近的行设为 focused。
    private func scheduleFocusSettle() {
        cancelFocusSettle()
        let wait = max(0, MotionPolicies.lyricFocusSettleSeconds)
        focusSettleTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled, manual, !isDragging, selectingByScroll else { return }
            if let index = centeredIndex, index != model.currentLyricIndex {
                focusedIndex = index
            } else {
                focusedIndex = nil
            }
            selectingByScroll = false
        }
    }

    private func tapLine(_ index: Int, _ line: LyricLine, proxy: ScrollViewProxy) {
        guard !isTapCoolingDown else { return }
        if focusedIndex == index {
            cancelAutoReturn()
            cancelFocusSettle()
            manual = false
            selectingByScroll = false
            focusedIndex = nil
            Haptics.lyricSeek()
            Task { await model.seek(to: line.start) }
            return
        }
        focusedIndex = index
        manual = true
        // 用户点选优先：结束滚动选行会话，后续布局重排的居中变化不得覆盖这次选择。
        selectingByScroll = false
        cancelAutoReturn()
        cancelFocusSettle()
        scheduleAutoReturn(proxy: proxy)
    }

    private func scheduleAutoReturn(proxy: ScrollViewProxy) {
        cancelAutoReturn()
        let dwell = max(0, l.autoReturnSeconds)
        autoReturnTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(dwell * 1_000_000_000))
            guard !Task.isCancelled else { return }
            manual = false
            focusedIndex = nil
            isDragging = false
            selectingByScroll = false
            cancelFocusSettle()
            scrollToCurrent(proxy: proxy, animated: !reduceMotion)
        }
    }

    private func cancelAutoReturn() {
        autoReturnTask?.cancel()
        autoReturnTask = nil
    }

    private func cancelFocusSettle() {
        focusSettleTask?.cancel()
        focusSettleTask = nil
    }

    private func resetBrowse() {
        manual = false
        focusedIndex = nil
        if isDragging { ignoreGesture = true } else { isDragging = false }
        selectingByScroll = false
        cancelAutoReturn()
        cancelFocusSettle()
    }

    private func backButton(proxy: ScrollViewProxy) -> some View {
        Button {
            manual = false
            focusedIndex = nil
            isDragging = false
            selectingByScroll = false
            cancelAutoReturn()
            cancelFocusSettle()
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
        focusedIndex = nil
        scrollToCurrent(proxy: proxy, animated: false)
    }

    private func scroll(proxy: ScrollViewProxy, to index: Int?, animated: Bool) {
        guard let index else { return }
        if animated && !reduceMotion {
            withAnimation(.spring(response: MotionPolicies.lyricAdvanceResponse,
                                  dampingFraction: MotionPolicies.lyricAdvanceDamping)) {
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

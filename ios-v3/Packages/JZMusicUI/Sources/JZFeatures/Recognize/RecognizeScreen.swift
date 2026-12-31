import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 识曲页（FR-REC-001/002/006/008/009/010/011；M7-S1）。
///
/// - 页面骨架：`ScrollView` + `VStack`；顶部 `Text("识曲")` 带 `screen.recognize`（既有
///   `testAllFiveTabsAreReachable` 断言它是 staticText）；右上「听 N 秒」菜单与设置页写同一 `SettingsStore`。
/// - 单按钮舞台：以 `model.isBusy` 区分——本轮进行中（启动间隙/聆听/辨认）点 = 取消，否则 = 开始（FR-REC-002；T107/T109）。
/// - 状态文案全部来自 `RecognizeModel`（字面量只在 `RecognizeCopy` / `FailureCopy`，G15/G24）。
/// - 结果卡/其它版本/历史只读模型快照；起播只经 `RecognizeModel` 调唯一队列入口（G16/G24 R2）。
@MainActor
public struct RecognizeScreen: View {
    private let model: RecognizeModel
    /// P6：识曲结果/其它版本/历史点播起播成功后自动打开播放页（旧版 `RecognizeView.play` 也 `showPlayer = true`，无例外）。
    private let onOpenPlayer: () -> Void

    public init(model: RecognizeModel, onOpenPlayer: @escaping () -> Void = {}) {
        self.model = model
        self.onOpenPlayer = onOpenPlayer
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                // 标准 SongRow 自己拥有 20pt 内容 inset（页面 16 + 行内 4）与整行反馈；
                // 其他区块保持页面 16pt 边距，识曲历史不再被外层二次缩进。
                header.padding(.horizontal, Spacing.l)
                backgroundToggle.padding(.horizontal, Spacing.l)
                stageBlock.padding(.horizontal, Spacing.l)
                statusBlock.padding(.horizontal, Spacing.l)
                resultSlot.padding(.horizontal, Spacing.l)
                // 其他版本行复用标准 SongRow（自带 20pt 内容 inset / 整行亮带）：区块标题保留页面边距，
                // 行本身不再套外层 16pt，否则内容变 36 inset 且亮带不铺满整行。
                otherVersionsSlot
                continueBlock.padding(.horizontal, Spacing.l)
                RecognizeHistorySection(history: model.history) { id in
                    Task {
                        if await model.playHistory(id) { onOpenPlayer() }
                    }
                }
            }
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("识曲")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 标题用页面内 `Text("识曲")`（`screen.recognize` 必须是 staticText）；导航栏只用右侧时长菜单。
            ToolbarItem(placement: .principal) {
                Color.clear
                    .frame(width: Spacing.xs, height: Spacing.xs)
                    .accessibilityHidden(true)
            }
            ToolbarItem(placement: .topBarTrailing) {
                durationMenu
            }
        }
        // 先订阅引擎状态再消费自动开录请求（K5）：Intent「听歌识曲」只投请求；首帧无请求时不自动开始。
        .task {
            await model.startObserving()
            await model.consumeAutoStartIfNeeded()
        }
        .onAppear { Task { await model.loadHistory() } }
        // 已在识曲页时再收到请求（页面已出现过、`.task` 不会重跑）：序号变化即消费一次。
        .onChange(of: model.autoStartRequest) { _, _ in
            Task { await model.consumeAutoStartIfNeeded() }
        }
    }

    // MARK: - T110：后台识别小卡开关（华为录屏「悬浮窗/后台识别」）

    private var backgroundToggle: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Toggle(isOn: Binding(
                get: { model.backgroundRecognitionEnabled },
                set: { enabled in model.setBackgroundRecognitionEnabled(enabled) })) {
                Text(RecognizeCopy.backgroundToggleTitle)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
            }
            .tint(Palette.accent)
            .accessibilityIdentifier("recognize.background.toggle")
            Text(RecognizeCopy.backgroundToggleDetail)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("recognize.background.detail")
        }
    }

    // MARK: - 顶部标题

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text("识曲")
                .font(Typography.pageTitle)
                .foregroundStyle(Palette.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("screen.recognize")
            Spacer(minLength: 0)
        }
    }

    // MARK: - 听 N 秒（FR-REC-001 / FR-SET-005；听中/辨认中禁用）

    private var durationMenu: some View {
        Menu {
            ForEach(SettingsPolicies.recognizeSecondsChoices, id: \.self) { seconds in
                Button {
                    model.setRecognizeSeconds(seconds)
                } label: {
                    if model.recognizeSeconds == seconds {
                        Label(RecognizeCopy.durationMenu(seconds), systemImage: "checkmark")
                    } else {
                        Text(RecognizeCopy.durationMenu(seconds))
                    }
                }
                .accessibilityIdentifier("recognize.duration.\(seconds)")
            }
        } label: {
            // U61：旧版右上「听 N 秒」= footnote(13) + 小箭头；U12：整块命中区 44pt。
            HStack(spacing: Spacing.xs) {
                Text(RecognizeCopy.durationMenu(model.recognizeSeconds))
                    .font(Typography.caption)
                Image(systemName: "chevron.down")
                    .font(Typography.micro.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Palette.accent)
            .frame(minHeight: RecognizeRowStyle.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityHint(Text(RecognizeA11y.durationMenuHint))
        .accessibilityIdentifier("recognize.duration.menu")
        .disabled(model.isBusy)
    }

    // MARK: - 舞台

    private var stageBlock: some View {
        RecognizeStage(phase: RecognizeStagePhase(state: model.state),
                       level: model.level,
                       remaining: model.remainingSeconds ?? model.recognizeSeconds,
                       totalSeconds: model.totalSeconds,
                       isBusy: model.isBusy,
                       onTap: handleStageTap)
    }

    private func handleStageTap() {
        // T109：isBusy 为真（本轮启动间隙/聆听/辨认）点按 = 取消；noMatch/failed 本轮已结束。
        if model.isBusy {
            Task { await model.cancel() }
        } else {
            Task { await model.start() }
        }
    }

    // MARK: - 状态文案 + 重试/去设置

    private var statusBlock: some View {
        // U61：旧版 phaseText = 标题 title3 + 详情 subheadline + 文字重试（标题/详情间距 4，按钮上距 8）。
        // 无权限是 v3 新增：主操作「去设置」用朱砂胶囊，重试保持文字按钮（旧版口径，不出现两个主按钮）。
        VStack(spacing: Spacing.xs) {
            Text(model.statusTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("recognize.status.title")
            if let detail = statusDetailText {
                Text(detail)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(statusDetailIdentifier)
            }
            if let retryTitle = model.retryButtonTitle {
                HStack(spacing: Spacing.s) {
                    if model.showsOpenSettings {
                        primaryAction(FailureCopy.recognizeOpenSettings,
                                      identifier: "recognize.openSettings",
                                      hint: RecognizeA11y.openSettingsHint) {
                            Task { await model.openSettings() }
                        }
                    }
                    secondaryAction(retryTitle,
                                    identifier: "recognize.retry",
                                    hint: RecognizeA11y.retryHint) {
                        Task { await model.start() }
                    }
                }
                .padding(.top, Spacing.s)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 失败态说明用 `recognize.failure.text`；其它态用 `recognize.status.detail`（两者互斥）。
    private var statusDetailText: String? {
        switch model.state {
        case .failed:
            return model.failedDetail
        case .result:
            return nil
        default:
            return model.statusDetail.isEmpty ? nil : model.statusDetail
        }
    }

    private var statusDetailIdentifier: String {
        if case .failed = model.state { return "recognize.failure.text" }
        return "recognize.status.detail"
    }

    /// 主操作（朱砂胶囊；旧版主按钮 44pt 高；U12 命中区 44pt）。
    private func primaryAction(_ title: String, identifier: String, hint: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.onAccent)
                .padding(.horizontal, Spacing.l)
                .frame(minHeight: RecognizeRowStyle.hitTarget)
                .background(Palette.accentFill)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
    }

    /// 文字操作（旧版 `retryMessage` 的「再听一次/再试一次」：subheadline semibold + 按压反馈；U12 命中区 44pt）。
    private func secondaryAction(_ title: String, identifier: String, hint: String,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: RecognizeRowStyle.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
    }

    // MARK: - 结果槽（结果卡 / 无结果提示都在卡里）

    @ViewBuilder
    private var resultSlot: some View {
        Group {
            if let result = model.result {
                RecognizeResultCard(result: result,
                                    isFavorite: model.isResultFavorite,
                                    onToggleFavorite: {
                                        Task { await model.toggleResultFavorite() }
                                    }) {
                    Task {
                        if await model.playMain() { onOpenPlayer() }
                    }
                }
                // U62：结果卡从底部顶入 + 淡入（旧版 `RecognizeView.resultSlot`：move(bottom)+opacity，spring 0.42/0.86）。
                .transition(reduceMotion
                            ? .opacity
                            : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion
                   ? .easeOut(duration: RecognizeMotion.reduceFade)
                   : .spring(response: MotionPolicies.recognizeResultInResponse,
                             dampingFraction: MotionPolicies.recognizeResultInDamping),
                   value: model.state)
    }

    // MARK: - T110：结果后「继续识别」（手动开新一轮；与华为结果页一致）

    @ViewBuilder
    private var continueBlock: some View {
        if case .result = model.state {
            secondaryAction(RecognizeCopy.continueRecognition,
                            identifier: "recognize.continue",
                            hint: RecognizeA11y.retryHint) {
                Task { await model.start() }
            }
        }
    }

    // MARK: - 其他版本（点行 = 其它版本整列起播）

    @ViewBuilder
    private var otherVersionsSlot: some View {
        if let result = model.result, !result.others.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    Text(RecognizeCopy.otherVersionsTitle)
                        .font(Typography.sectionTitle)
                        .foregroundStyle(Palette.primaryText)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("recognize.other.section")
                    Spacer(minLength: Spacing.s)
                    Text(RecognizeCopy.otherVersionsCount(result.others.count))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("recognize.other.count")
                }
                .padding(.horizontal, Spacing.l)
                VStack(spacing: 0) {
                    ForEach(Array(result.others.enumerated()), id: \.offset) { index, row in
                        RecognizeVersionRowView(index: index, row: row) {
                            Task {
                        if await model.playOther(row.track.id) { onOpenPlayer() }
                    }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

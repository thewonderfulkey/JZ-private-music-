import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载面板（四入口共用）：三档选择 / 解析中 / 低档确认 / 进度 / 完成 / 失败。
/// 只读 `DownloadModel` 的推导状态，命令全部回给模型。
@MainActor
public struct DownloadPanel: View {
    private let model: DownloadModel

    public init(model: DownloadModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            dragHandle
            VStack(alignment: .leading, spacing: Spacing.l) {
                header
                content
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.l)
            .padding(.top, Spacing.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 2026-12-29 老板口径（第二次修订，对齐多歌手选择弹层）：半遮盖的底部面板——
        // 上方页面由 DownloadPanelLayer 的 0.45 遮罩压暗；面板本身全宽贴底、完全不透明，只留上圆角，
        // 底色铺满底部安全区与屏幕底边严丝合缝（面板区域内看不到后面的控件）。
        // 内部音质分组用 `Palette.surface` 抬起，和纸底分层。
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: Radius.sheet,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: Radius.sheet,
                style: .continuous
            )
            .fill(Palette.background)
            .overlay {
                UnevenRoundedRectangle(
                    topLeadingRadius: Radius.sheet,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: Radius.sheet,
                    style: .continuous
                )
                .strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        // 下载真正开始（进入 downloading，旧版 DownloadFlow「下载开始」给 success；完成不给）。
        // 用 Bool 边沿而不是 panelPhase：进度每次刷新都会换 item，直接监听 phase 会连震。
        .onChange(of: isDownloadingPhase) { was, isNow in
            if isNow && !was { Haptics.success() }
        }
    }

    /// 拖动指示条（U60；旧版系统 sheet 的 drag indicator）：视觉仍是 36×4 短条，热区 20pt 高；
    /// 下拉超过 `dragDismissDistance` 关闭，VoiceOver 激活也可关闭；遮罩 / 「关闭」/「取消」路径不变。
    private var dragHandle: some View {
        Capsule()
            .fill(Palette.secondaryText.opacity(0.35))
            .frame(width: DownloadPanelMetrics.handleWidth,
                   height: DownloadPanelMetrics.handleHeight)
            .frame(maxWidth: .infinity)
            .frame(height: DownloadPanelMetrics.handleHitHeight)
            .padding(.top, Spacing.xs)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: DownloadPanelMetrics.dragStartDistance)
                    .onEnded { value in
                        if value.translation.height > DownloadPanelMetrics.dragDismissDistance {
                            model.closePanel()
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("下拉关闭下载面板")
            .accessibilityHint("也可点「关闭」或遮罩")
            .accessibilityIdentifier("sheet.download.handle")
            .accessibilityAction { model.closePanel() }
    }

    private var isDownloadingPhase: Bool {
        if case .downloading = model.panelPhase { return true }
        return false
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("下载")
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.download")
                if let track = model.selectedTrack {
                    Text("\(track.title) · \(track.artistLine)")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("sheet.download.track")
                }
            }
            Spacer(minLength: Spacing.s)
            Button {
                model.closePanel()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.download.close")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.panelPhase {
        case .choosingTier:
            if let track = model.selectedTrack {
                tierList(for: track)
            }
        case .preparing:
            status(FailureCopy.downloadPreparing)
        case .confirming(let item):
            confirming(item)
        case .duplicate(let prompt):
            DownloadDuplicatePromptView(prompt: prompt, model: model)
        case .downloading(let item):
            downloading(item)
        case .verifying:
            status(FailureCopy.downloadVerifying)
        case .completed(let item):
            completed(item)
        case .failed(let failure):
            failed(failure)
        }
    }

    /// 三档选择（2026-12-29 第二次修订：老板反馈旧的三块大按钮太丑）。
    /// 改成「选择音质」分组列表：三行同一张 surface 卡片 + 0.5pt 分隔线，每行 =
    /// 档位徽标（128K/320K/FLAC）+ 档位名 + 一句说明 + 下载箭头；按压缩放沿用全局 `.jzPress`。
    private func tierList(for track: DisplayedTrack) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(FailureCopy.downloadChooseQuality)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .padding(.leading, Spacing.xs)
            VStack(spacing: 0) {
                ForEach(Array(QualityTier.allCases.enumerated()), id: \.element.rawValue) { index, tier in
                    Button {
                        Task { await model.request(track: track, quality: tier) }
                    } label: {
                        tierRow(tier)
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("sheet.download.tier.\(tier.rawValue)")
                    if index < QualityTier.allCases.count - 1 {
                        Rectangle()
                            .fill(Palette.primaryText.opacity(0.08))
                            .frame(height: 0.5)
                            .padding(.leading, DownloadPanelMetrics.tierDividerInset)
                    }
                }
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
            )
        }
    }

    private func tierRow(_ tier: QualityTier) -> some View {
        HStack(spacing: Spacing.m) {
            Text(tierBadge(tier))
                .font(Typography.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.accent)
                .frame(width: DownloadPanelMetrics.tierBadgeSide,
                       height: DownloadPanelMetrics.tierBadgeSide)
                .background(
                    RoundedRectangle(cornerRadius: DownloadPanelMetrics.tierBadgeRadius,
                                     style: .continuous)
                        .fill(Palette.accent.opacity(0.14))
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tier.displayName)
                    .font(Typography.body.weight(.medium))
                    .foregroundStyle(Palette.primaryText)
                Text(FailureCopy.qualityHint(tier))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: Spacing.s)
            Image(systemName: "arrow.down.circle")
                .font(Typography.body)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: DownloadPanelMetrics.tierRowHeight)
        .contentShape(Rectangle())
    }

    /// 档位徽标短标签（与三档一一对应；不是音质判定，只是选项标识）。
    private func tierBadge(_ tier: QualityTier) -> String {
        switch tier {
        case .standard: return "128K"
        case .high: return "320K"
        case .lossless: return "FLAC"
        }
    }

    private func status(_ text: String) -> some View {
        HStack(spacing: Spacing.s) {
            ProgressView()
            Text(text)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("sheet.download.status")
        }
    }

    private func confirming(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(Typography.body)
                    .foregroundStyle(Palette.warning)
                    .accessibilityHidden(true)
                Text(FailureCopy.qualityLower(requested: item.requestedQuality,
                                              actual: item.actualQuality ?? item.requestedQuality))
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.download.status")
            }
            HStack(spacing: Spacing.m) {
                Button {
                    Task { await model.confirm() }
                } label: {
                    Text(FailureCopy.downloadContinue)
                        .font(Typography.body)
                }
                .jzPrimaryButton()
                .accessibilityIdentifier("sheet.download.confirm")

                Button {
                    Task { await model.decline() }
                } label: {
                    Text(FailureCopy.downloadCancel)
                        .font(Typography.body)
                }
                .jzSecondaryButton()
                .accessibilityIdentifier("sheet.download.cancel")
            }
        }
    }

    private func downloading(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                ProgressView()
                Text(FailureCopy.downloadInProgress + " " + progressText(item))
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("sheet.download.status")
            }
            ProgressView(value: item.progress.fraction)
                .tint(Palette.accent)
                .accessibilityIdentifier("sheet.download.progress")
            Button {
                Task { await model.cancelPending() }
            } label: {
                Text(FailureCopy.downloadCancel)
                    .font(Typography.body)
            }
            .jzSecondaryButton()
            .accessibilityIdentifier("sheet.download.cancel")
        }
    }

    private func completed(_ item: DownloadItem) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: "checkmark.circle.fill")
                .font(Typography.title)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(FailureCopy.downloadDone)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.download.status")
                Text(completedDetail(item))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
    }

    private func failed(_ failure: AppFailure) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(Typography.body)
                    .foregroundStyle(Palette.warning)
                    .accessibilityHidden(true)
                Text(FailureCopy.message(for: failure))
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.download.status")
            }
            if let track = model.selectedTrack {
                tierList(for: track)
            }
        }
    }

    private func progressText(_ item: DownloadItem) -> String {
        let fraction = item.progress.fraction
        let percent = Int((fraction * 100).rounded())
        return "\(percent)%"
    }

    private func completedDetail(_ item: DownloadItem) -> String {
        let quality = (item.actualQuality ?? item.requestedQuality).displayName
        return "\(quality) · \(ByteText.text(item.progress.receivedBytes))"
    }
}

/// 保存位置：恢复默认 / 用系统目录选择器换目录（选择动作由入口层 `downloadOverlay` 承接）。
struct DownloadSaveLocationSheet: View {
    private let model: DownloadModel
    private let onClose: () -> Void
    private let onPick: () -> Void

    init(model: DownloadModel, onClose: @escaping () -> Void, onPick: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
        self.onPick = onPick
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack(spacing: Spacing.s) {
                Text(FailureCopy.downloadSaveLocation)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                Button(action: onClose) {
                    Text("关闭")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("downloads.saveLocation.close")
            }

            // G-4：头部/弹层/设置共用 `DownloadBreadcrumb`（默认 `JZ 音乐 › Download/Music`；自定义 `保存位置 › 目录名`）。
            // 这里先给 breadcrumb，再给完整路径做技术细节；不再把 displayName + path 拼成重复路径。
            Text(DownloadBreadcrumb.text(for: model.saveLocation))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("downloads.saveLocation.current")
            Text(model.saveLocation?.path ?? "")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.saveLocation.fullPath")

            Button {
                Task { await model.resetSaveLocation() }
            } label: {
                Text(FailureCopy.downloadSaveLocationDefault)
                    .font(Typography.body)
                    .frame(maxWidth: .infinity)
            }
            .jzSecondaryButton()
            .accessibilityIdentifier("downloads.saveLocation.default")

            Button(action: onPick) {
                Text(FailureCopy.downloadSaveLocationNewFolder)
                    .font(Typography.body)
                    .frame(maxWidth: .infinity)
            }
            .jzPrimaryButton()
            .accessibilityIdentifier("downloads.saveLocation.pick")

            if let alert = model.alert, alert == .saveLocationFailed {
                Text(FailureCopy.downloadSaveLocationFailed)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("downloads.saveLocation.failed")
            }
        }
        .padding(Spacing.l)
        .presentationDetents([.medium])
        // U68/U60：保存位置 sheet 同纸底。
        .presentationBackground(Palette.background)
    }
}

private enum DownloadPanelMetrics {
    static let handleWidth: CGFloat = 36
    static let handleHeight: CGFloat = 4
    /// 三档选项行：单行最小高度 / 左侧档位徽标边长与圆角 / 分隔线左缩进（对齐文字起点）。
    static let tierRowHeight: CGFloat = 64
    static let tierBadgeSide: CGFloat = 40
    static let tierBadgeRadius: CGFloat = 10
    static let tierDividerInset: CGFloat = 64
    /// 把手触摸/拖拽热区高度（视觉短条 4pt 在热区内垂直居中）。
    static let handleHitHeight: CGFloat = 20
    /// 下拉关闭手势的最小识别位移。
    static let dragStartDistance: CGFloat = 8
    /// 下拉超过该位移即关闭面板。
    static let dragDismissDistance: CGFloat = 32
}

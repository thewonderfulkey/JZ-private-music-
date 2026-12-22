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
        // U60：旧版下载 sheet 为纸底 + 弹层圆角；内部音质行用 `Palette.surface` 抬起，和纸底分层。
        .background(Palette.background)
        .clipShape(RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5)
        )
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

    private func tierList(for track: DisplayedTrack) -> some View {
        VStack(spacing: Spacing.s) {
            ForEach(QualityTier.allCases, id: \.rawValue) { tier in
                Button {
                    Task { await model.request(track: track, quality: tier) }
                } label: {
                    HStack(spacing: Spacing.s) {
                        Text(tier.displayName)
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.down.circle")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .padding(Spacing.m)
                    .background(Palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                            .strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("sheet.download.tier.\(tier.rawValue)")
            }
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
                .buttonStyle(.jzPress)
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
            .buttonStyle(.jzPress)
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
        return "\(quality) · \(ByteText.megabytes(item.progress.receivedBytes))"
    }
}

/// 未解决清单（失败 + 已完成但文件丢失）：整段可选中文本 + 分享（ShareLink 复制）+ 重跑。
struct DownloadUnresolvedSheet: View {
    private let model: DownloadModel
    private let onClose: () -> Void

    init(model: DownloadModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack(spacing: Spacing.s) {
                Text(FailureCopy.downloadUnresolved)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                Button(action: onClose) {
                    Text("关闭")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("downloads.unresolved.close")
            }

            if model.unresolvedText.isEmpty {
                Text(FailureCopy.downloadUnresolvedEmpty)
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("downloads.unresolved.text")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(model.unresolvedText)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.primaryText)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("downloads.unresolved.text")
                }
            }

            HStack(spacing: Spacing.m) {
                ShareLink(item: model.unresolvedText) {
                    Label(FailureCopy.downloadUnresolvedCopy, systemImage: "doc.on.doc")
                        .font(Typography.body)
                }
                .disabled(model.unresolvedText.isEmpty)
                .accessibilityIdentifier("downloads.unresolved.copy")

                Button {
                    Task { await model.retryUnresolved() }
                } label: {
                    Label(FailureCopy.downloadUnresolvedRerun, systemImage: "arrow.clockwise")
                        .font(Typography.body)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("downloads.unresolved.rerun")
            }
        }
        .padding(Spacing.l)
        .presentationDetents([.medium, .large])
        // U68/U60：下载子弹层统一纸底（旧版 sheet 纸底；不改 detent 与流程）。
        .presentationBackground(Palette.background)
        .task { await model.copyUnresolved() }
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
            .buttonStyle(.jzPress)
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
    /// 把手触摸/拖拽热区高度（视觉短条 4pt 在热区内垂直居中）。
    static let handleHitHeight: CGFloat = 20
    /// 下拉关闭手势的最小识别位移。
    static let dragStartDistance: CGFloat = 8
    /// 下拉超过该位移即关闭面板。
    static let dragDismissDistance: CGFloat = 32
}

import SwiftUI
import JZCore
import JZUI

/// 下载页行：`SongRow` 只负责标题/副标题/时长，下载状态区加在外层（不改 `SongRow`）。
struct DownloadRow: View {
    private let item: DownloadItem
    private let isEditing: Bool
    private let isSelected: Bool
    private let onTap: () -> Void
    private let onCancel: () -> Void
    private let onDelete: () -> Void
    private let onRetry: () -> Void

    init(item: DownloadItem,
         isEditing: Bool,
         isSelected: Bool,
         onTap: @escaping () -> Void,
         onCancel: @escaping () -> Void,
         onDelete: @escaping () -> Void,
         onRetry: @escaping () -> Void) {
        self.item = item
        self.isEditing = isEditing
        self.isSelected = isSelected
        self.onTap = onTap
        self.onCancel = onCancel
        self.onDelete = onDelete
        self.onRetry = onRetry
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            if isEditing {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(Typography.body)
                    .foregroundStyle(isSelected ? Palette.accent : Palette.secondaryText)
                    .accessibilityIdentifier("downloads.row.select")
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                SongRow(track: item.track, identifier: "downloads.row", onTap: onTap)
                statusLine
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isEditing {
                swipeActions
            }
        }
    }

    private var statusLine: some View {
        HStack(spacing: Spacing.s) {
            Text(statusText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.row.status")
            if item.status == .downloading {
                ProgressView(value: item.progress.fraction)
                    .tint(Palette.accent)
                    .accessibilityIdentifier("downloads.row.progress")
            }
            if item.needsRedownload {
                Button(FailureCopy.downloadRedownload) {
                    onRetry()
                }
                .font(Typography.caption)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
                .accessibilityIdentifier("downloads.row.redownload")
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var swipeActions: some View {
        switch item.status {
        case .queued, .resolving, .awaitingConfirmation, .downloading, .verifying:
            Button(role: .destructive) {
                onCancel()
            } label: {
                Text(FailureCopy.downloadCancel)
            }
            .accessibilityIdentifier("downloads.row.cancel")
        case .completed:
            Button(role: .destructive) {
                onDelete()
            } label: {
                Text(FailureCopy.downloadDelete)
            }
            .accessibilityIdentifier("downloads.row.delete")
        case .failed:
            Button {
                onRetry()
            } label: {
                Text(FailureCopy.downloadRetry)
            }
            .accessibilityIdentifier("downloads.row.retry")
        case .cancelled:
            EmptyView()
        }
    }

    private var statusText: String {
        switch item.status {
        case .queued:
            return FailureCopy.downloadQueued
        case .resolving:
            return FailureCopy.downloadPreparing
        case .awaitingConfirmation:
            return FailureCopy.qualityLower(requested: item.requestedQuality,
                                            actual: item.actualQuality ?? item.requestedQuality)
        case .downloading:
            return FailureCopy.downloadInProgress + " " + percentText
        case .verifying:
            return FailureCopy.downloadVerifying
        case .completed:
            if item.fileMissing {
                return FailureCopy.downloadFileMissing
            }
            let quality = (item.actualQuality ?? item.requestedQuality).displayName
            let bytes = ByteText.megabytes(item.progress.receivedBytes)
            return FailureCopy.downloadDone + " · " + quality + " · " + bytes
        case .failed:
            return item.failure.map(FailureCopy.message(for:)) ?? FailureCopy.failed
        case .cancelled:
            return FailureCopy.downloadCancel
        }
    }

    private var percentText: String {
        let fraction = item.progress.fraction
        guard fraction > 0 else { return "" }
        let percent = Int((fraction * 100).rounded())
        return "\(percent)%"
    }
}

/// 下载页固定 header：首数 / 体积 / 保存路径 / 播放全部 / 随机 / 歌手筛选 / 未解决 + 本页搜索。
struct DownloadHeader: View {
    @Bindable private var model: DownloadModel
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onUnresolved: () -> Void
    private let onSaveLocation: () -> Void

    init(model: DownloadModel,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onUnresolved: @escaping () -> Void,
         onSaveLocation: @escaping () -> Void) {
        self.model = model
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onUnresolved = onUnresolved
        self.onSaveLocation = onSaveLocation
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            titleRow
            locationRow
            actionRow
            searchField
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text("下载")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier("screen.downloads")
            Spacer(minLength: Spacing.s)
            Text("\(model.completedCount) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.count")
            Text(ByteText.megabytes(model.completedBytes))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.size")
        }
    }

    private var locationRow: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onSaveLocation) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder")
                    Text(model.saveLocation?.displayName ?? "").lineLimit(1)
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.surface)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("downloads.saveLocation")

            Text(model.saveLocation?.path ?? "")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier("downloads.path")

            Spacer(minLength: Spacing.s)

            Button {
                model.isEditing.toggle()
                model.selection.removeAll()
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: model.isEditing ? "checkmark" : "checklist")
                    Text(model.isEditing ? "完成" : "编辑")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.surface)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("downloads.edit")
        }
    }

    private var actionRow: some View {
        HStack(spacing: Spacing.s) {
            chip("播放全部", symbol: "play.fill", identifier: "downloads.playAll",
                 action: onPlayAll)
            chip("随机", symbol: "shuffle", identifier: "downloads.shuffle",
                 action: onShuffle)
            artistMenu
            Spacer(minLength: Spacing.s)
            chip(unresolvedTitle, symbol: "exclamationmark.bubble",
                 identifier: "downloads.unresolved", action: onUnresolved)
        }
    }

    private func chip(_ title: String, symbol: String, identifier: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var unresolvedTitle: String {
        let title = FailureCopy.downloadUnresolved
        guard model.unresolvedCount > 0 else { return title }
        return title + " " + String(model.unresolvedCount)
    }

    private var artistMenu: some View {
        Menu {
            Button("全部歌手") {
                model.selectedArtist = nil
            }
            .accessibilityIdentifier("downloads.artist.all")
            ForEach(model.artists, id: \.self) { name in
                Button(name) {
                    model.selectedArtist = name
                }
                .accessibilityIdentifier("downloads.artist.\(name)")
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "line.3.horizontal.decrease")
                Text(model.selectedArtist ?? "全部歌手").lineLimit(1)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(Capsule())
        }
        .accessibilityIdentifier("downloads.artistFilter")
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField("搜歌名、歌手、专辑", text: $model.query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("downloads.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

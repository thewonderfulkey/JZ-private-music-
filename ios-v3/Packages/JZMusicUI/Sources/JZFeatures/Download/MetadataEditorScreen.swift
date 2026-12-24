import Foundation
import SwiftUI
import PhotosUI
import JZCore
import JZDomain
import JZUI

/// 编辑歌曲信息（FR-LIB-003/004/005/006）：
/// 手填字段 + 逐字段锁定 + 对齐检查（记录值 / 文件值）+ 以文件为准 + 重新匹配 + 写回文件。
///
/// 写回参数由 Domain 侧从列表值组装，这里只调 `LocalLibraryModel.writeback`（G20）。
@MainActor
public struct MetadataEditorScreen: View {
    private let model: LocalLibraryModel
    private let track: DisplayedTrack
    private let onClose: () -> Void

    @State private var title: String
    @State private var artist: String
    @State private var album: String
    @State private var lyrics: String = ""
    @State private var coverData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var isSaving = false

    public init(model: LocalLibraryModel, track: DisplayedTrack,
                onClose: @escaping () -> Void) {
        self.model = model
        self.track = track
        self.onClose = onClose
        _title = State(initialValue: track.title)
        _artist = State(initialValue: track.artists.joined(separator: "/"))
        _album = State(initialValue: track.album)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    basicFields
                    coverField
                    alertSection
                    lockHint
                    alignmentSection
                    writebackSection
                }
                .padding(Spacing.l)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("编辑歌曲信息")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        model.endEditing(track.id)
                        onClose()
                    }
                    .accessibilityIdentifier("editor.close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task { await save() }
                    }
                    .disabled(!canSave || isSaving)
                    .accessibilityIdentifier("editor.save")
                }
            }
        }
        .task {
            await model.start()
            await model.refreshAlignment(for: track.id)
            prefillLyricsIfNeeded()
        }
        .onChange(of: photoItem) { _, next in
            Task { await loadCover(next) }
        }
        .overlay {
            if isSaving {
                VStack(spacing: Spacing.s) {
                    ProgressView()
                    Text("正在保存并匹配…")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("editor.saving")
                }
                .padding(Spacing.l)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5)
                )
            }
        }
    }

    // MARK: - 手填字段

    private var basicFields: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            fieldLabel("歌名（必填）")
            textInput("歌名", text: $title, identifier: "editor.title")
            lockRow(.title)

            fieldLabel("歌手")
            textInput("歌手", text: $artist, identifier: "editor.artist")
            lockRow(.artist)

            fieldLabel("专辑")
            textInput("专辑", text: $album, identifier: "editor.album")
            lockRow(.album)

            fieldLabel("歌词")
            lyricsInput
            lockRow(.lyrics)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
    }

    private func textInput(_ placeholder: String, text: Binding<String>,
                           identifier: String) -> some View {
        TextField(placeholder, text: text)
            .font(Typography.body)
            .foregroundStyle(Palette.primaryText)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            .accessibilityIdentifier(identifier)
    }

    private var lyricsInput: some View {
        TextField("歌词", text: $lyrics, axis: .vertical)
            .font(Typography.body)
            .foregroundStyle(Palette.primaryText)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .lineLimit(3...8)
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            .accessibilityIdentifier("editor.lyrics")
    }

    // MARK: - 封面

    private var coverField: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            fieldLabel("封面")
            HStack(alignment: .top, spacing: Spacing.m) {
                // U59：72pt 封面预览（旧版同尺寸）；未选新图走 RemoteImage，取不到就占位。
                EditorCoverPreview(urlString: track.coverURL, data: coverData)
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text(coverData == nil ? "不动封面就保持现有封面" : "已选新封面")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("editor.cover.state")
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text("选新封面")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .accessibilityIdentifier("editor.cover.pick")
                }
                Spacer(minLength: 0)
            }
            lockRow(.cover)
        }
    }

    private func loadCover(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            if let data {
                coverData = data
            }
        } catch {
            model.alertText = FailureCopy.message(for: .unknown("editor-cover"))
        }
    }

    // MARK: - 锁定

    @ViewBuilder
    private var alertSection: some View {
        if let alertText = model.alertText {
            HStack(spacing: Spacing.s) {
                Text(alertText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("editor.alert")
                Spacer(minLength: Spacing.s)
                Button {
                    model.dismissAlert()
                } label: {
                    Text("关闭")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("editor.alert.close")
            }
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        }
    }

    private var lockHint: some View {
        Text("手填的字段不会被自动匹配覆盖")
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .accessibilityIdentifier("editor.lockHint")
    }

    private func lockRow(_ field: MetadataField) -> some View {
        HStack(spacing: Spacing.s) {
            Text("锁定" + field.displayName)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Spacer(minLength: Spacing.s)
            Toggle("锁定", isOn: lockBinding(field))
                .labelsHidden()
                .tint(Palette.accent)
                .accessibilityIdentifier("editor.lock." + field.rawValue)
        }
    }

    private func lockBinding(_ field: MetadataField) -> Binding<Bool> {
        Binding(
            get: { model.isLocked(field, for: track.id) },
            set: { next in
                Task { await toggleLock(field, to: next) }
            }
        )
    }

    private func toggleLock(_ field: MetadataField, to next: Bool) async {
        guard model.isLocked(field, for: track.id) != next else { return }
        await model.toggleLock(field, for: track.id)
    }

    // MARK: - 写回

    private var writebackSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let progress = model.writebackProgress, model.isWritingBack {
                ProgressView(value: writebackFraction(progress))
                    .tint(Palette.accent)
                    .accessibilityIdentifier("editor.writeback.progress")
                HStack(spacing: Spacing.s) {
                    Text(writebackText(progress))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("editor.writeback.text")
                    Spacer(minLength: Spacing.s)
                    Button {
                        Task { await model.stopWriteback() }
                    } label: {
                        Text("停止")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("editor.writeback.stop")
                }
            }
            if let report = model.writebackReport {
                Text(report.summary)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("editor.writeback.report")
                ForEach(report.failed, id: \.trackID) { failure in
                    Text(FailureCopy.message(for: failure.failure))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("editor.writeback.failure")
                }
            }
            Button {
                Task { await model.writeback([track.id]) }
            } label: {
                Text("写回文件")
                    .font(Typography.body)
                    .foregroundStyle(Palette.surface)
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.accent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .disabled(model.isWritingBack)
            .opacity(model.isWritingBack ? 0.4 : 1)
            .accessibilityIdentifier("editor.writeback")
        }
    }

    private func writebackFraction(_ progress: WritebackProgress) -> Double {
        guard progress.total > 0 else { return 0 }
        return min(1, Double(progress.finished) / Double(progress.total))
    }

    private func writebackText(_ progress: WritebackProgress) -> String {
        var text = "\(progress.finished) / \(progress.total)"
        if let currentTitle = progress.currentTitle, !currentTitle.isEmpty {
            text += " · " + currentTitle
        }
        return text
    }

    // MARK: - 保存

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() async {
        guard canSave, !isSaving else { return }
        isSaving = true
        // `edit` 在 Domain 侧保存后自动匹配缺失信息（锁定字段不被覆盖），这里不另写一套匹配。
        await model.edit(trackID: track.id, title: title, artist: artist, album: album,
                         lyrics: lyrics.isEmpty ? nil : lyrics, cover: coverData)
        isSaving = false
        model.endEditing(track.id)
        onClose()
    }
}

/// 对齐检查面板：逐字段状态 / 记录值 / 文件值 + 以文件为准 / 重新匹配。
@MainActor
extension MetadataEditorScreen {
    // MARK: - 对齐检查

    var alignmentSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text("对齐检查")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("editor.alignment")
                Spacer(minLength: Spacing.s)
                Button {
                    Task {
                        await model.adoptFileTruth(for: track.id)
                        applyReportValues()
                    }
                } label: {
                    Text("以文件为准")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("editor.adopt")

                Button {
                    Task { await model.rematch(for: track.id) }
                } label: {
                    Text("重新匹配")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("editor.rematch")
            }

            if let report = model.report(for: track.id) {
                if report.fileUnreadable {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.warning)
                            .accessibilityHidden(true)
                        Text("文件读不出来，先确认文件还在")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .accessibilityIdentifier("editor.alignment.unreadable")
                    }
                }
                alignmentLegend
                ForEach(report.rows) { row in
                    alignmentRow(row)
                }
            } else {
                Text("正在检查")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("editor.alignment.loading")
            }
        }
    }

    /// U59：对齐状态图例（旧版 footer 的 ✓/橙/蓝/灰说明，用现有 `Alignment.State` 真值映射，不新算规则）。
    /// 旧版绿/蓝在 Palette 没有对应令牌（本片不改 JZUI、不写死色值）：一致用主文字、不一致用主色（朱砂）、
    /// 缺失用警告橙、空用次文字灰，并统一配图标（`alignmentSymbol`）区分。
    private var alignmentLegend: some View {
        HStack(spacing: Spacing.m) {
            ForEach(LocalLibraryPolicies.Alignment.State.allCases, id: \.rawValue) { state in
                HStack(spacing: Spacing.xs) {
                    Image(systemName: alignmentSymbol(state))
                        .font(Typography.micro)
                        .foregroundStyle(alignmentTint(state))
                    Text(state.displayName)
                        .font(Typography.micro)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("editor.alignment.legend")
    }

    private func alignmentSymbol(_ state: LocalLibraryPolicies.Alignment.State) -> String {
        switch state {
        case .equal: return "checkmark.circle.fill"
        case .different: return "arrow.triangle.2.circlepath"
        case .missing: return "exclamationmark.triangle.fill"
        case .empty: return "minus.circle"
        }
    }

    private func alignmentTint(_ state: LocalLibraryPolicies.Alignment.State) -> Color {
        switch state {
        case .equal: return Palette.primaryText
        case .different: return Palette.accent
        case .missing: return Palette.warning
        case .empty: return Palette.secondaryText
        }
    }

    private func alignmentRow(_ row: AlignmentRow) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text(row.field.displayName)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("editor.alignment.row")
                Spacer(minLength: Spacing.s)
                Image(systemName: alignmentSymbol(row.state))
                    .font(Typography.caption)
                    .foregroundStyle(alignmentTint(row.state))
                    .accessibilityHidden(true)
                Text(row.state.displayName)
                    .font(Typography.caption)
                    .foregroundStyle(alignmentTint(row.state))
                    .accessibilityIdentifier("editor.alignment.state")
            }
            // U59：记录值 / 文件值从「两列并排」改成上下两行（旧版两列挤、长值读不全）。
            alignmentValue("记录：", row.recordValue)
            alignmentValue("文件：", row.fileValue)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private func alignmentValue(_ label: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(label)
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
            Text(value ?? "—")
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    /// 以文件为准之后把新的记录值带回手填框（值来自对齐报告的只读投影，不另存一份）。
    private func applyReportValues() {
        guard let report = model.report(for: track.id) else { return }
        for row in report.rows {
            guard let value = row.fileValue, !value.isEmpty else { continue }
            switch row.field {
            case .title: title = value
            case .artist: artist = value
            case .album: album = value
            case .lyrics: lyrics = value
            case .cover, .duration: break
            }
        }
    }

    func prefillLyricsIfNeeded() {
        guard lyrics.isEmpty, let report = model.report(for: track.id) else { return }
        if let row = report.rows.first(where: { $0.field == .lyrics }) {
            lyrics = row.fileValue ?? ""
        }
    }
}

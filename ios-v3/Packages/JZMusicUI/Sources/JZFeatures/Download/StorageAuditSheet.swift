import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 存储自检（FR-DATA-004）：各目录占用 + 四类垃圾（孤儿 / 废纸篓 / 导入暂存 / 临时文件）+ 清理。
///
/// 只展示 `StorageAuditReport` 的投影；清理走 `LocalLibraryServing.cleanStorage`，
/// 不碰播放队列、不碰下载记录（列表只有下载记录一个真值源）。
@MainActor
public struct StorageAuditSheet: View {
    private let model: LocalLibraryModel
    private let onClose: () -> Void

    @State private var asksClean = false

    public init(model: LocalLibraryModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    summarySection
                    directorySection
                    garbageSection
                }
                .padding(Spacing.l)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("存储自检")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", action: onClose)
                        .accessibilityIdentifier("audit.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await model.refreshAudit() }
                    } label: {
                        Text("重新扫描")
                    }
                    .accessibilityIdentifier("audit.reload")
                }
            }
            .confirmationDialog("清理这些残留文件？", isPresented: $asksClean, titleVisibility: .visible) {
                Button("清理", role: .destructive) {
                    Task { await model.clean(Set(StorageAuditCategory.allCases)) }
                }
                .accessibilityIdentifier("audit.clean.confirm")
                Button("取消", role: .cancel) {}
            }
        }
        .task {
            await model.start()
            await model.refreshAudit()
        }
    }

    // MARK: - 汇总

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("可清理 " + ByteText.megabytes(model.audit.garbageBytes))
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("audit.summary")
            Text("只删上面四类残留；歌曲文件和下载记录都不动")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    // MARK: - 目录占用

    private var directorySection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("目录占用")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("audit.section.directories")
            ForEach(LocalLibraryPolicies.StorageAudit.auditedDirectories, id: \.self) { path in
                HStack(spacing: Spacing.s) {
                    Text(path)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("audit.directory")
                    Spacer(minLength: Spacing.s)
                    Text(ByteText.megabytes(model.audit.directoryBytes[path] ?? 0))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.primaryText)
                }
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            }
        }
    }

    // MARK: - 四类垃圾

    private var garbageSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("可清理的垃圾")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("audit.section.garbage")
            ForEach(StorageAuditCategory.allCases, id: \.rawValue) { category in
                garbageRow(category)
            }
            // U59/U70：清理是不可逆危险动作（旧版 role: .destructive）→ 红字 + 红 10% 底（与设置清空胶囊同令牌）。
            Button {
                asksClean = true
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "trash")
                    Text("清理")
                }
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(Palette.danger)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Capsule().fill(Palette.danger.opacity(0.10)))
                .overlay(Capsule().strokeBorder(Palette.danger.opacity(0.25), lineWidth: 0.5))
                .opacity(model.audit.isEmpty ? 0.4 : 1)
            }
            .buttonStyle(.jzPress)
            .disabled(model.audit.isEmpty)
            .accessibilityIdentifier("audit.clean")
        }
    }

    private func garbageRow(_ category: StorageAuditCategory) -> some View {
        HStack(spacing: Spacing.s) {
            Text(category.displayName)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("audit.category." + category.rawValue)
            Spacer(minLength: Spacing.s)
            Text(ByteText.megabytes(model.audit.bytes(for: category)))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

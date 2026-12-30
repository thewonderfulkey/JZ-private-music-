import Foundation
import SwiftUI
import JZCore
import JZUI

/// 音源详情（U47/U68）：标题固定、信息可滚；无直链，无 resolved 时显示 FailureCopy.noSource。
/// T81：原封面技术胶囊（容器/码率/平台/品质/已下载）移到这里；并展示曲风来源与编辑入口。
@MainActor
struct SourceSheet: View {
    private let model: PlayerModel
    private let downloads: DownloadModel
    private let genre: GenreModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsGenre = false

    init(model: PlayerModel, downloads: DownloadModel, genre: GenreModel) {
        self.model = model
        self.downloads = downloads
        self.genre = genre
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.s)
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    genreSection
                    if let audio = model.state.resolved {
                        infoRows(audio)
                    } else {
                        Text(FailureCopy.message(for: .noSource))
                            .font(Typography.body)
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.s)
                .padding(.bottom, Spacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $showsGenre) {
            GenreSheet(model: model, genre: genre)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Palette.background)
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("音源详情")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.source")
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.source.close")
        }
    }

    // MARK: - 曲风（T81）

    private var genreSection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .top, spacing: Spacing.m) {
                Text("曲风")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: SourceMetrics.labelSide, alignment: .leading)
                Text(genre.summary)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.source.genre")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("来源：\(genre.sourceLabel)")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("sheet.source.genre.source")
            Button {
                showsGenre = true
            } label: {
                Text("编辑曲风")
                    .font(Typography.body)
                    .foregroundStyle(Palette.accent)
                    .padding(.vertical, Spacing.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.source.genre.edit")
        }
    }

    private func infoRows(_ audio: ResolvedAudio) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            infoRow("后端", audio.backend.rawValue, identifier: "sheet.source.backend")
            infoRow("容器", audio.facts.container.rawValue, identifier: "sheet.source.container")
            infoRow("实测码率", "\(audio.facts.measuredKbps) kbps", identifier: "sheet.source.kbps")
            infoRow("体积", bytesText(audio.facts.totalBytes), identifier: "sheet.source.bytes")
            infoRow("解析方式", methodText(audio.facts.method), identifier: "sheet.source.method")
            infoRow("身份结论", identityText(audio.identity), identifier: "sheet.source.identity")
            infoRow("来源平台", platformText, identifier: "sheet.source.platform")
            infoRow("品质", qualityText(audio), identifier: "sheet.source.quality")
            infoRow("已下载", downloadedText, identifier: "sheet.source.downloaded")
        }
    }

    private func infoRow(_ title: String, _ value: String, identifier: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .frame(width: SourceMetrics.labelSide, alignment: .leading)
            Text(value)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier(identifier)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var platformText: String {
        guard let track = model.current else { return "—" }
        // M8-6：平台短名唯一源（B 站榜行写「B站」，不写「本地文件」）。
        return PlatformText.shortName(for: track)
    }

    private func qualityText(_ audio: ResolvedAudio) -> String {
        if audio.facts.container.isLossless { return "无损" }
        let kbps = audio.facts.measuredKbps
        if kbps >= PlayerLayout.highBitrateKbps { return "320k 档" }
        if kbps > 0 { return "实测 \(kbps)kbps" }
        return "未知"
    }

    private var downloadedText: String {
        guard let track = model.current else { return "—" }
        let downloaded = downloads.items.contains { $0.track.id == track.id && $0.status == .completed }
        return downloaded ? "已下载" : "未下载"
    }

    private func bytesText(_ bytes: Int64) -> String {
        let megabytes = Double(bytes) / SourceMetrics.bytesPerMegabyte
        return String(format: "%.1f MB", megabytes)
    }

    private func methodText(_ method: AudioFacts.Method) -> String {
        switch method {
        case .rangeSniff: return "字节头嗅探"
        case .headOnly: return "只取文件头"
        case .localFile: return "本地文件实测"
        case .declared: return "接口自报（未验）"
        }
    }

    private func identityText(_ verdict: IdentityVerdict) -> String {
        guard let evidence = verdict.evidence else { return "身份未过闸" }
        return "同一录音 · \(evidenceText(evidence))"
    }

    private func evidenceText(_ evidence: IdentityEvidence) -> String {
        switch evidence {
        case .exactTitle: return "歌名完全一致"
        case .containedTitle: return "歌名互相包含"
        case .similarTitle: return "歌名高度相似"
        case .albumDuration: return "专辑与时长一致"
        }
    }
}

private enum SourceMetrics {
    static let bytesPerMegabyte: Double = 1_048_576
    static let labelSide: CGFloat = 76
}

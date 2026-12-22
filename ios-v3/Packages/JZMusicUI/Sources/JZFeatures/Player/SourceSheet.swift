import Foundation
import SwiftUI
import JZCore
import JZUI

/// 音源详情（U47/U68）：标题固定、6 行只读信息可滚；无直链，无 resolved 时显示 FailureCopy.noSource。
@MainActor
struct SourceSheet: View {
    private let model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.s)
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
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

    private func infoRows(_ audio: ResolvedAudio) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            infoRow("后端", audio.backend.rawValue, identifier: "sheet.source.backend")
            infoRow("容器", audio.facts.container.rawValue, identifier: "sheet.source.container")
            infoRow("实测码率", "\(audio.facts.measuredKbps) kbps", identifier: "sheet.source.kbps")
            infoRow("体积", bytesText(audio.facts.totalBytes), identifier: "sheet.source.bytes")
            infoRow("解析方式", methodText(audio.facts.method), identifier: "sheet.source.method")
            infoRow("身份结论", identityText(audio.identity), identifier: "sheet.source.identity")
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

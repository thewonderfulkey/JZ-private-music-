import SwiftUI
import JZCore
import JZUI

/// 曲风编辑弹层（T81）：受控词表多选（最多 3 个）→ 保存并锁定；已锁定时可恢复自动。
/// 只调 `GenreModel`（真值在唯一 `GenreStore`），不在这里另写映射或持久化。
@MainActor
struct GenreSheet: View {
    private let model: PlayerModel
    private let genre: GenreModel

    @Environment(\.dismiss) private var dismiss
    @State private var selected: [String] = []

    init(model: PlayerModel, genre: GenreModel) {
        self.model = model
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
                    status
                    options
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.s)
                .padding(.bottom, Spacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            actions
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.s)
                .padding(.bottom, Spacing.l)
        }
        .onAppear { selected = genre.tags }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("编辑曲风")
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("sheet.genre")
                if let title = model.current?.title, !title.isEmpty {
                    Text(title)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.genre.close")
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("当前：\(genre.summary)\(genre.tags.isEmpty ? "" : " · \(genre.sourceLabel)")")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.genre.current")
            Text("从受控词表选择，最多 \(GenreVocabulary.maxTagsPerTrack) 个；保存后锁定，自动补全不再覆盖。")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var options: some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(GenreVocabulary.canonicalTags, id: \.self) { tag in
                let isSelected = selected.contains(tag)
                Button {
                    toggle(tag)
                } label: {
                    Text(tag)
                        .font(Typography.body.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Palette.onAccent : Palette.primaryText)
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, Spacing.xs)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(isSelected ? Palette.accentFill : Palette.surface))
                        .overlay(Capsule().strokeBorder(Palette.secondaryText.opacity(0.25),
                                                        lineWidth: 1))
                }
                .buttonStyle(.jzPress)
                .disabled(!isSelected && selected.count >= GenreVocabulary.maxTagsPerTrack)
                .opacity(!isSelected && selected.count >= GenreVocabulary.maxTagsPerTrack ? 0.4 : 1)
                .accessibilityAddTraits(isSelected ? .isSelected : AccessibilityTraits())
                .accessibilityIdentifier("sheet.genre.option.\(tag)")
            }
        }
    }

    private var actions: some View {
        HStack(spacing: Spacing.m) {
            if genre.isLocked {
                Button {
                    Task {
                        await genre.clearUserLock()
                        dismiss()
                    }
                } label: {
                    Text("恢复自动")
                        .font(Typography.body)
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, Spacing.l)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Palette.surface))
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("sheet.genre.reset")
            }
            Spacer(minLength: 0)
            Button {
                Task {
                    await genre.setUserGenres(selected)
                    dismiss()
                }
            } label: {
                Text("保存")
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.l)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Palette.accentFill))
            }
            .buttonStyle(.jzPress)
            .disabled(selected.isEmpty)
            .opacity(selected.isEmpty ? 0.4 : 1)
            .accessibilityIdentifier("sheet.genre.save")
        }
    }

    private func toggle(_ tag: String) {
        if let index = selected.firstIndex(of: tag) {
            selected.remove(at: index)
        } else if selected.count < GenreVocabulary.maxTagsPerTrack {
            selected.append(tag)
        }
    }
}

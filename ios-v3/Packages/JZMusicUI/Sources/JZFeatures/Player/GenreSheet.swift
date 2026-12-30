import SwiftUI
import JZCore
import JZUI

/// 标签编辑弹层（T81/T82）：五类受控词表（曲风/流派、语言/地区、年代、情绪/场景、乐器）分组多选，
/// 按每类上限与总上限选择 → 保存并锁定；已锁定时可恢复自动。只调 `GenreModel`（真值在唯一 `GenreStore`），
/// 不在这里另写映射、配额或持久化。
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
                    ForEach(GenreCategory.allCases, id: \.self) { category in
                        categorySection(category)
                    }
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
                Text("编辑曲风标签")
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
            Text("已选 \(selected.count) 个，最多 \(GenreVocabulary.maxTagsPerTrack) 个（\(GenreVocabulary.quotaDescription)）；可靠来源不足 \(GenreVocabulary.targetMinimumTags) 个时只显示已有的，不猜；保存后锁定，自动补全不再覆盖。")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sheet.genre.hint")
        }
    }

    private func categorySection(_ category: GenreCategory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(category.title)
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("sheet.genre.category.\(category.rawValue)")
            FlowLayout(spacing: Spacing.s) {
                ForEach(GenreVocabulary.terms(in: category), id: \.name) { term in
                    option(term.name)
                }
            }
        }
    }

    private func option(_ tag: String) -> some View {
        let isSelected = selected.contains(tag)
        let canSelect = isSelected || GenreVocabulary.canAdd(tag, to: selected)
        return Button {
            selected = GenreVocabulary.toggling(tag, in: selected)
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
        .disabled(!canSelect)
        .opacity(canSelect ? 1 : 0.4)
        .accessibilityAddTraits(isSelected ? .isSelected : AccessibilityTraits())
        .accessibilityIdentifier("sheet.genre.option.\(tag)")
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
                // 保存页统一口径（CHANGELOG 6019）：本页立即收起，写入交给异步 Task；
                // 不在 await 之后才 dismiss（弹层在写入期间会因锁定状态重排，dismiss 可能失效）。
                let tags = selected
                dismiss()
                Task { await genre.setUserGenres(tags) }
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
}

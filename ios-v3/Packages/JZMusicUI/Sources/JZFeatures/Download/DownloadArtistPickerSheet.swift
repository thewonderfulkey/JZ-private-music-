import SwiftUI
import Foundation
import JZCore
import JZUI

/// 下载页歌手筛选弹层（M8-10 T12；M8-11 性能/样式重做）：
/// - 全部歌手置顶 + 名字模糊搜索（同一 `ArtistSearchRules` 引擎），空查询显示按曲数排序的完整歌手列；
/// - 索引在弹层打开 / 下载列表版本变化时**一次**构建（`DownloadListQuery.artistFilterIndex`）：
///   归一化（ICU 拼音/繁简/全角）只在构建时做一次，输入时只做字符串比较与过滤；
/// - 视觉：大标题 + 曲数摘要 + 固定搜索框（清空按钮常驻占位，避免条件插入改变输入框层级丢焦点）
///   + 分组标题 + 简洁列表行；`JZRowShell` 默认 `.standard` 按压（不套歌曲行的扩散亮带）。
@MainActor
struct DownloadArtistPickerSheet: View {
    @Bindable private var model: DownloadModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var index: [DownloadListQuery.DownloadArtistFilterEntry] = []
    @State private var indexedRevision = -1
    @FocusState private var searchFocused: Bool

    init(model: DownloadModel) {
        self.model = model
        _index = State(initialValue: DownloadListQuery.artistFilterIndex(model.items))
        _indexedRevision = State(initialValue: model.revision)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasQuery: Bool {
        !trimmedQuery.isEmpty
    }

    var body: some View {
        let visible = DownloadListQuery.filterArtistIndex(index, query: trimmedQuery)
        VStack(spacing: 0) {
            header
            searchField
            sectionHeader(shown: visible.count)
            ScrollView {
                LazyVStack(spacing: 0) {
                    allRow
                    if hasQuery && visible.isEmpty {
                        emptySearch
                    } else {
                        ForEach(visible) { entry in
                            artistRow(entry)
                        }
                    }
                }
                .padding(.bottom, Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("downloads.artistPicker.list")
        }
        .background(Palette.background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("downloads.artistPicker")
        .task(id: model.revision) {
            // 打开时 init 已构建一次；只有弹层期间下载列表版本变化才重建。
            guard indexedRevision != model.revision else { return }
            index = DownloadListQuery.artistFilterIndex(model.items)
            indexedRevision = model.revision
        }
        .task {
            // 打开即可输入（键盘出现后点外面仍可收起，由全局手势负责）。
            await Task.yield()
            searchFocused = true
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("筛选歌手")
                    .font(Typography.title.weight(.bold))
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("downloads.artistPicker.title")
                Text("\(index.count) 位歌手 · 共 \(model.items.count) 首")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .accessibilityIdentifier("downloads.artistPicker.summary")
            }
            Spacer(minLength: Spacing.s)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.artistPicker.close")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.m)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            TextField("搜歌手名字或片段", text: $query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityIdentifier("downloads.artistPicker.search")
            // 常驻占位（只切 opacity/disabled）：条件插入会改变 HStack 层级，输入时焦点会被重建丢掉。
            Button {
                query = ""
                DispatchQueue.main.async { searchFocused = true }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .opacity(query.isEmpty ? 0 : 1)
            .disabled(query.isEmpty)
            .accessibilityHidden(query.isEmpty)
            .accessibilityLabel("清空歌手搜索")
            .accessibilityIdentifier("downloads.artistPicker.clearSearch")
        }
        .padding(.leading, Spacing.m)
        .padding(.trailing, Spacing.xs)
        .frame(minHeight: 48)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    private func sectionHeader(shown: Int) -> some View {
        HStack(spacing: Spacing.s) {
            Text(hasQuery ? "匹配 \(shown) 位歌手" : "全部歌手")
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.artistPicker.section")
            Spacer(minLength: 0)
            if hasQuery {
                Button("清空搜索") {
                    query = ""
                    DispatchQueue.main.async { searchFocused = true }
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.accent)
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("downloads.artistPicker.clearQuery")
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.xs)
    }

    private var allRow: some View {
        JZRowShell(identifier: "downloads.artist.all",
                   accessibilityLabel: "全部歌手，\(model.items.count) 首",
                   accessibilityValue: model.selectedArtist == nil ? "当前" : nil,
                   isSelected: model.selectedArtist == nil,
                   delaysAction: false,
                   action: {
                       model.selectedArtist = nil
                       dismiss()
                   }) {
            rowContent(title: "全部歌手",
                       count: model.items.count,
                       selected: model.selectedArtist == nil)
        }
        .padding(.bottom, Spacing.xs)
    }

    private func artistRow(_ entry: DownloadListQuery.DownloadArtistFilterEntry) -> some View {
        let selected = model.selectedArtist == entry.name
        return JZRowShell(identifier: "downloads.artist.\(entry.name)",
                          accessibilityLabel: "\(entry.name)，\(entry.count) 首",
                          accessibilityValue: selected ? "当前" : nil,
                          isSelected: selected,
                          delaysAction: false,
                          action: {
                              model.selectedArtist = entry.name
                              dismiss()
                          }) {
            rowContent(title: entry.name, count: entry.count, selected: selected)
        }
    }

    private func rowContent(title: String, count: Int, selected: Bool) -> some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Text(title)
                .font(Typography.body.weight(selected ? .semibold : .regular))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Spacer(minLength: Spacing.s)
            Text("\(count) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
            Image(systemName: "checkmark")
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 16)
                .opacity(selected ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.l)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var emptySearch: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text("没有找到匹配的歌手")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("downloads.artistPicker.empty")
            Text("换个名字片段试试")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .padding(.top, Spacing.xxl)
        .frame(maxWidth: .infinity)
    }
}

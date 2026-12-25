import SwiftUI
import Foundation
import JZCore
import JZUI

/// 下载页歌手筛选弹层（M8-10 T12）：替代原先横滑 12 位 + 末尾「全部歌手」菜单。
/// - 顶部搜索框（名字片段模糊匹配，同一 `ArtistSearchRules` 引擎），「全部歌手」固定置顶；
/// - 每位歌手显示曲数（`DownloadListQuery.artistCounts` 单一口径），按曲数/名字排序；
/// - 行用 `JZRowShell` 亮带（与收藏页一致）；选中后立即写回 `DownloadModel.selectedArtist` 并收起。
@MainActor
struct DownloadArtistPickerSheet: View {
    @Bindable private var model: DownloadModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    init(model: DownloadModel) {
        self.model = model
    }

    private struct Group: Identifiable {
        let name: String
        let count: Int
        var id: String { name }
    }

    private var allGroups: [Group] {
        let counts = DownloadListQuery.artistCounts(model.items)
        return model.artists
            .map { Group(name: $0, count: counts[$0] ?? 0) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
    }

    private var visibleGroups: [Group] {
        let names = DownloadListQuery.filterArtists(allGroups.map(\.name), query: query)
        let allowed = Set(names)
        return allGroups.filter { allowed.contains($0.name) }
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField
            ScrollView {
                LazyVStack(spacing: 0) {
                    allRow
                    Divider().overlay(Palette.primaryText.opacity(0.08))
                    if !trimmedQuery.isEmpty && visibleGroups.isEmpty {
                        emptySearch
                    } else {
                        ForEach(visibleGroups) { group in
                            artistRow(group)
                        }
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
            .scrollIndicators(.hidden)
        }
        .background(Palette.background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("downloads.artistPicker")
        .task {
            // 打开即可输入（键盘出现后点外面仍可收起，由全局手势负责）。
            await Task.yield()
            searchFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("筛选歌手")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("downloads.artistPicker.title")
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
        .padding(.bottom, Spacing.s)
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
            if !query.isEmpty {
                Button {
                    query = ""
                    // 与 SearchHeader 一致：下一主循环重新聚焦，避免被全局点外收键盘抢走焦点。
                    DispatchQueue.main.async { searchFocused = true }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel("清空歌手搜索")
                .accessibilityIdentifier("downloads.artistPicker.clearSearch")
            }
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: 44)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.row)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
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
            rowContent(title: "全部歌手", count: model.items.count, selected: model.selectedArtist == nil)
        }
    }

    private func artistRow(_ group: Group) -> some View {
        let selected = model.selectedArtist == group.name
        return JZRowShell(identifier: "downloads.artist.\(group.name)",
                          accessibilityLabel: "\(group.name)，\(group.count) 首",
                          accessibilityValue: selected ? "当前" : nil,
                          isSelected: selected,
                          delaysAction: false,
                          action: {
                              model.selectedArtist = group.name
                              dismiss()
                          }) {
            rowContent(title: group.name, count: group.count, selected: selected)
        }
    }

    private func rowContent(title: String, count: Int, selected: Bool) -> some View {
        HStack(spacing: Spacing.m) {
            Text(String(title.prefix(1)))
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(selected ? Palette.onAccent : Palette.secondaryText)
                .frame(width: 36, height: 36)
                .background(Circle().fill(selected ? Palette.accentFill : Palette.surface))
                .accessibilityHidden(true)
            Text(title)
                .font(Typography.body.weight(selected ? .semibold : .regular))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Spacer(minLength: Spacing.s)
            Text("\(count) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
            if selected {
                Image(systemName: "checkmark")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Spacing.l)
        .frame(minHeight: 56)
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
        .padding(.top, Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

import Foundation
import JZCore

/// 批量编辑的「当前可见行」选择规则（唯一选择真值仍是 `DownloadModel.selection`）。
/// 可见范围 = `visibleItems`（搜索 + 歌手筛选之后），全选/剪枝都不另存一份选择集。
@MainActor
extension DownloadModel {
    public var visibleSelectableIDs: Set<String> {
        Set(visibleItems.map { $0.id.rawValue.uuidString })
    }

    public var allVisibleSelected: Bool {
        let visible = visibleSelectableIDs
        return !visible.isEmpty && visible.isSubset(of: selection)
    }

    public func toggleSelectAllVisible() {
        let visible = visibleSelectableIDs
        if allVisibleSelected {
            selection.subtract(visible)
        } else {
            selection.formUnion(visible)
        }
    }

    /// 筛选/列表变化时按旧版口径剪掉不可见项（`BatchSelection.pruning` 同义）。
    public func pruneSelectionToVisible() {
        let visible = visibleSelectableIDs
        guard !selection.isSubset(of: visible) else { return }
        selection = selection.intersection(visible)
    }
}

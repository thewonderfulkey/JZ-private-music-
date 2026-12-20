import SwiftUI

/// Tab 保活（U21）下的「重入」信号：外壳在已访问 Tab 被再次切入时自增。
///
/// 旧版切 Tab 会重建整页，已 push 的详情页随之重建、`.task` 重跑；保活后页面只建一次，
/// 依赖可变本地数据的详情页（如「最近播放」：切 Tab 期间播了新歌 / 在设置里清空历史）
/// 需要按这个信号重读自己的数据源。只发信号、不存业务数据（数据仍由各页从唯一数据源读）。
private struct TabReentryTickKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    /// 已访问 Tab 再次被切入时自增；首次访问不增（页面自己的 `.task` 负责首读）。
    var tabReentryTick: Int {
        get { self[TabReentryTickKey.self] }
        set { self[TabReentryTickKey.self] = newValue }
    }
}

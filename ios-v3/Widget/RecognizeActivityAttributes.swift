import ActivityKit
import JZCore

/// 识曲实时活动共享属性（T107；同一份文件必须同时编译进 App 与 Widget 两个 target）。
///
/// - `ContentState` 直接复用 JZCore 的 `RecognizeActivitySnapshot`（Codable/Hashable/Sendable）；
/// - 不用 App Group、不读主 App 文件：只传文字/秒数状态，不传封面图；
/// - App 侧适配器：`App/RecognizeActivityPublisherLive.swift`；Widget 侧：`JZWidgets.swift`。
struct RecognizeActivityAttributes: ActivityAttributes {
    typealias ContentState = RecognizeActivitySnapshot

    init() {}
}

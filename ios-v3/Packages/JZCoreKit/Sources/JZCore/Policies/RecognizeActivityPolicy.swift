import Foundation

/// 识曲实时活动「何时发布、发布什么」的唯一策略（T107/T109；纯函数，可测）。
///
/// 口径：
/// - App 在前台（active）一律不发（`nil`）→ App 内不显示小卡；回到 App 结束活动；
/// - `idle` → `nil`；
/// - `listening/resolving/result/noMatch/failed` → 对应快照（result 的标题/歌手与结果卡同源：
///   有 `main` 取 `main`，没有 `main` 用 `heard` 兜底，和 `RecognizeResultCard` 一致）；
/// - T109：一轮结束（noMatch/failed）后小卡保留该状态，供用户在别的 App 里手动点「重试」；
///   不再有自动续轮，也不再因为会话结束而提前撤掉 noMatch 小卡。
public enum RecognizeActivityPolicy {
    public static func snapshot(for state: RecognizeActivityState,
                                appActive: Bool,
                                isFavorite: Bool = false) -> RecognizeActivitySnapshot? {
        guard !appActive else { return nil }
        switch state {
        case .idle:
            return nil
        case .listening(let remainingSeconds, let totalSeconds):
            let total = max(0, totalSeconds)
            let remaining = min(max(0, remainingSeconds), total)
            return RecognizeActivitySnapshot(phase: .listening,
                                             remainingSeconds: remaining,
                                             totalSeconds: total,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "")
        case .resolving:
            return RecognizeActivitySnapshot(phase: .resolving,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "")
        case .result(let result):
            let main = result.main
            return RecognizeActivitySnapshot(phase: .result,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: main?.title ?? result.heard.title,
                                             artist: main?.artistLine ?? result.heard.artistLine,
                                             failureTitle: "",
                                             failureDetail: "",
                                             isFavorite: isFavorite)
        case .noMatch:
            return RecognizeActivitySnapshot(phase: .noMatch,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: "",
                                             failureDetail: "")
        case .failed(let title, let detail):
            return RecognizeActivitySnapshot(phase: .failed,
                                             remainingSeconds: 0,
                                             totalSeconds: 0,
                                             title: "",
                                             artist: "",
                                             failureTitle: title,
                                             failureDetail: detail)
        }
    }
}

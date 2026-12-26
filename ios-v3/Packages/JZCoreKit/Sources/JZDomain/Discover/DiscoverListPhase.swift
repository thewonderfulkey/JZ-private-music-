import JZCore

/// 发现各列表/详情页统一阶段（T34 随 `ArtistDetailModel` 迁入 JZDomain，供领域模型与视图共用）：
/// 页面模型只暴露这个，视图只按它渲染（三态 + 空态）。
public enum DiscoverListPhase: Equatable, Sendable {
    case loading
    case ready
    case empty
    case failed(AppFailure)
}

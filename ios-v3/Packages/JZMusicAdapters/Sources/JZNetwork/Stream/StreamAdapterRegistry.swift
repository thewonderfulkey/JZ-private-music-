import Foundation
import JZCore
import JZDomain

/// 取流后端注册表：组装全部 12 条腿（QQ 2 / 网易 4 / 酷我 4 / 酷狗 2，架构 §9.2）。
/// 新增一家 = 新增一个适配器文件 + 这里加一行；业务层拿 `all` 或按平台过滤，不改业务。
public struct StreamAdapterRegistry: Sendable {
    /// 全部取流腿。顺序只影响同轮候选的收集顺序，不决定择优（择优在 QualityPicker）。
    public let all: [any StreamAdapting]

    public init(transport: any HTTPTransport) {
        self.all = [
            CyapiQQAdapter(transport: transport),
            LuoyueQQAdapter(transport: transport),
            GdstudioNeteaseAdapter(transport: transport),
            NeteasePlayerAdapter(transport: transport),
            OiapiNeteaseAdapter(transport: transport),
            MetingNeteaseAdapter(transport: transport),
            YaohuKuwoAdapter(transport: transport),
            KuwoOfficialAdapter(transport: transport),
            IkunKuwoAdapter(transport: transport),
            XinghaiKuwoAdapter(transport: transport),
            KugouPlayInfoAdapter(transport: transport),
            XinghaiKugouAdapter(transport: transport),
        ]
    }

    /// 某平台的全部后端（旧版 SourceRegistry.adapters(for:) 的语义）。
    public func adapters(for platform: MusicPlatform) -> [any StreamAdapting] {
        all.filter { $0.capabilities.platforms.contains(platform) }
    }
}

import Foundation
import JZCore
import JZDomain

/// 歌单导入四平台适配器注册表（唯一注册点；App 组合根构造后把 `all` 传给 `PlaylistImportEngine`）。
/// 删除一家 = 删数组一行 + 删适配器文件；引擎自动降级（缺适配器 → `platformUnsupported`）。
public struct PlaylistImportAdapterRegistry: Sendable {
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public var all: [any PlaylistImportAdapting] {
        [
            QQPlaylistImportAdapter(transport: transport),
            NeteasePlaylistImportAdapter(transport: transport),
            KuwoPlaylistImportAdapter(transport: transport),
            KugouPlaylistImportAdapter(transport: transport),
        ]
    }
}

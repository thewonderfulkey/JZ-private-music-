import Foundation
import JZCore

/// owner 作用域的 Now Playing 视图：音乐/助眠引擎只拿各自视图，锁屏写入/清除与远程命令统一经仲裁路由。
///
/// - `update` / `clear`：只在当前 owner == 本视图 owner 时转发给底层；旧 owner 迟到写入被丢弃。
/// - `commands`：经仲裁器的唯一底层订阅（单泵）投递；只有当前 owner == 本视图 owner 且命令在白名单内才收到。
struct ScopedNowPlayingPort: NowPlayingPort {
    let owner: AudioOwner
    let arbiter: AudioSessionArbiter

    func update(_ item: NowPlayingItem) async {
        await arbiter.forwardNowPlayingUpdate(item, from: owner)
    }

    func clear() async {
        await arbiter.forwardNowPlayingClear(from: owner)
    }

    func commands() async -> AsyncStream<NowPlayingCommand> {
        await arbiter.commands(for: owner)
    }
}

extension AudioSessionArbiter {
    /// `AudioOwnerRouting`：返回绑定到某 owner 的 `NowPlayingPort`。
    /// 同步协议要求 → `nonisolated`；视图不缓存 owner，判定在异步转发/投递时由 actor 串行完成，
    /// 因此 owner 切换后旧视图的迟到写入自然被丢弃。
    public nonisolated func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort {
        ScopedNowPlayingPort(owner: owner, arbiter: self)
    }
}

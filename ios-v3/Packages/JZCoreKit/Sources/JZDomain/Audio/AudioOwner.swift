import Foundation

/// 音频会话的三类 owner（FR-PLAY-014 / FR-SLEEP-006；架构 §5.12）。
/// 任意时刻最多一个 owner；切换由 `AudioSessionArbiter` 唯一裁决，不用 `isSleeping` 之类跨模块标志。
public enum AudioOwner: String, Sendable, Equatable, CaseIterable {
    case music
    case sleep
    case recognize
}

/// owner 仲裁端口（SleepEngine / App 接线只用它；不直接碰 session）。
public protocol AudioOwnerArbitrating: Sendable {
    func acquire(_ owner: AudioOwner) async
    func release(_ owner: AudioOwner) async
    func currentOwner() async -> AudioOwner?
    /// 被新 owner 抢占时回调（让位）：旧 owner 只停声/保留状态，不自行 release session。
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async
}

/// 锁屏/远程命令按 owner 路由（旧 2.4.110 根因：音乐/助眠抢写 Now Playing、锁屏命令跟错 owner）。
public protocol AudioOwnerRouting: Sendable {
    /// 返回绑定到某 owner 的 `NowPlayingPort`：update/clear 只在当前 owner 匹配时生效；
    /// commands 只把当前 owner 允许的命令交给该 owner（sleep 只收 play/pause/toggle，忽略 next/prev/seek）。
    func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort
}

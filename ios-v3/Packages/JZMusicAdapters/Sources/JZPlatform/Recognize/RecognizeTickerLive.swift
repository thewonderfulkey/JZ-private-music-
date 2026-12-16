import Foundation
import JZDomain

/// 识曲倒计时的一秒节拍（`RecognizeTicking` 的真实实现）。
///
/// 只负责「可取消地睡一秒」：倒计时/状态机/取消语义都在 `RecognizeEngine`；
/// 测试注入假 ticker 即可瞬时推进，不碰真实时钟。
public struct RecognizeTickerLive: RecognizeTicking {
    public init() {}

    public func tick() async throws {
        try await Task.sleep(for: .seconds(1))
    }
}

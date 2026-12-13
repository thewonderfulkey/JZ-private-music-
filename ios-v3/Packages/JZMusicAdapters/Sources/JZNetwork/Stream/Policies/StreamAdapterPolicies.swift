import Foundation

/// 取流适配器自己的传输策略（重试/退避这类"每腿"限额）。
/// 取流质量、验真阈值不在这里——那些只在 JZCore/StreamPolicies 有唯一一份；
/// 本文件放 JZNetwork 里适配器腿专属的少数字段，位置按 G01 白名单（/Policies/）。
enum StreamAdapterPolicies {
    /// 落月 v3 风控码（110001）二次尝试前的退避（旧版 400ms，同口径）。
    static let luoyueRetryBackoff = Duration.milliseconds(400)
    /// 落月风控码最多再补一次请求（旧版 retry once；总尝试次数 = 1 + 本值）。
    static let luoyueExtraAttempts = 1
}

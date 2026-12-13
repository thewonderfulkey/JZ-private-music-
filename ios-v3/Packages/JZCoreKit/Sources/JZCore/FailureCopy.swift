import Foundation

/// 用户可见的失败/空态文案唯一出处（NFR-MULTI-007；G15 只认这里的字符串）。
public enum FailureCopy {
    public static let retry = "重试"
    public static let allPlatformsFailed = "四个平台都没有结果，检查网络后重试"
    public static let timedOut = "超时"
    public static let failed = "失败"
    public static let noLyrics = "暂无歌词"
    public static let lyricsLoading = "歌词加载中…"
    public static let downloadPreparing = "正在解析音源…"
    public static let downloadInProgress = "下载中…"
    public static let downloadCancel = "取消"
    public static let downloadContinue = "继续下载"

    public static func platformStatus(_ name: String, resultCount: Int?) -> String {
        guard let resultCount else { return "\(name) \(failed)" }
        return "\(name) \(resultCount)"
    }

    public static func lyricsEmpty(_ reason: LyricsEmptyReason) -> String {
        switch reason {
        case .noCandidate: return "暂无歌词（词源没有收录）"
        case .tooFewLines: return "暂无歌词（词源行数太少）"
        case .rejectedByIdentity: return "暂无歌词（词源都不是这首歌）"
        }
    }

    public static func message(for failure: AppFailure) -> String {
        switch failure {
        case .offline: return "网络不可用，等网恢复后重试"
        case .timeout: return "请求超时，稍后重试"
        case .cancelled: return "已取消"
        case .noSource: return "这首暂无音源"
        case .identityRejected: return "音源身份不对，已拦下"
        case .decodeFailed: return "数据解析失败"
        case .placeholderRejected: return "只拿到提示音，不是这首歌"
        case .encryptedRejected: return "音源是加密格式，不能播"
        case .fakeHTTP200: return "音源地址返回的是网页，不是音频"
        case .permissionDenied: return "权限未开启"
        case .diskFull: return "存储空间不足"
        case .fileMissing: return "文件不见了"
        case .verifyFailed: return "音源校验没过"
        case .platformUnavailable(let platform): return "\(platform.rawValue) 暂不可用"
        case .httpStatus(let code): return "服务器返回 \(code)"
        case .unknown: return "出了点问题，重试一次"
        }
    }

    public static func qualityLower(requested: QualityTier, actual: QualityTier) -> String {
        "只有\(actual.displayName)，还要下载吗？"
    }
}

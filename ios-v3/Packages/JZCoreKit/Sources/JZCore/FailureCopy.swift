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
    public static let downloadDone = "下载完成"
    public static let downloadQueued = "排队中…"
    public static let downloadVerifying = "正在校验…"
    public static let downloadRetry = "重试"
    public static let downloadDelete = "删除"
    public static let downloadDeleted = "已删除"
    public static let downloadUnresolved = "未解决清单"
    public static let downloadUnresolvedEmpty = "没有未解决的歌"
    public static let downloadUnresolvedCopy = "复制"
    public static let downloadUnresolvedRerun = "重跑"
    public static let downloadFileMissing = "文件丢失"
    public static let downloadRedownload = "重新下载"
    public static let downloadSaveLocation = "保存位置"
    public static let downloadSaveLocationDefault = "恢复默认"
    public static let downloadSaveLocationNewFolder = "新建文件夹"
    public static let downloadSaveLocationFailed = "这个目录不能写，已回到默认目录"
    public static let downloadAlready = "已下载过，在下载页里"
    /// T130：覆盖旧条目删除失败的内部码（引擎返回；用户文案见 `downloadDuplicateDeleteFailed`）。
    public static let downloadDuplicateDeleteFailedCode = "download-delete-failed"
    /// T130：覆盖本地时旧条目没删掉（不静默、不继续下载）。
    public static let downloadDuplicateDeleteFailed = "旧的那份没删掉，先没下载；检查存储后再试"
    public static let downloadWifiOnly = "仅 Wi-Fi 下载已开启"
    public static let downloadDeleteConfirm = "删除后文件一起删掉，确定吗？"
    public static let downloadBatchDelete = "删除所选"
    public static let exportFavoritesEmpty = "还没有收藏数据，先收藏几首歌再导出"
    public static let exportFavoritesFailed = "导出失败，稍后再试"
    /// 一键导出诊断的失败提示（K9/K10；与收藏导出提示分开，不暴露内部错误码）。
    public static let exportDiagnosticsFailed = "导出诊断没成功，确认存储空间后再试"
    public static let discoverEmpty = "这里暂时没有内容，稍后重试"
    public static let discoverStaleNotice = "刚才没刷新成功，先显示上次的内容"
    public static let discoverImageFailed = "图片暂时取不到"
    /// S2 网易歌单子行失败行标题（原因由 `discoverNeteasePlaylistReason` 拼真实失败原因；不造假）。
    public static let discoverNeteasePlaylistUnavailable = "网易歌单暂时取不到"

    public static func discoverNeteasePlaylistReason(_ failure: AppFailure) -> String {
        "\(discoverNeteasePlaylistUnavailable)：\(message(for: failure))"
    }

    public static func exportFavoritesDone(_ fileName: String) -> String {
        "已导出到「文件 › JZ 音乐 › 诊断」：\(fileName)"
    }

    /// 一键导出诊断的成功提示：点名文件名并告诉用户下一步（发给发包的人）。
    public static func exportDiagnosticsDone(_ fileName: String) -> String {
        "已导出到「文件 › JZ 音乐 › 诊断」：\(fileName)，把这个文件发给发包的人"
    }

    public static func platformStatus(_ name: String, resultCount: Int?) -> String {
        guard let resultCount else { return "\(name) \(failed)" }
        return "\(name) \(resultCount)"
    }

    public static func lyricsEmpty(_ reason: LyricsEmptyReason) -> String {
        switch reason {
        case .noCandidate: return "暂无歌词（词源没有收录）"
        case .tooFewLines: return "暂无歌词（词源行数太少）"
        case .rejectedByIdentity: return "暂无歌词（词源都不是这首歌）"
        case .rejectedByQuality: return "暂无歌词（词源内容异常，已拦截）"
        case .rejectedByDuration: return "暂无歌词（词源版本对不上）"
        case .instrumental: return "该歌曲为纯音乐，没有歌词"
        }
    }

    public static func message(for failure: AppFailure) -> String {
        switch failure {
        case .offline: return "网络不可用，等网恢复后重试"
        case .timeout: return "请求超时，稍后重试"
        case .cancelled: return "已取消"
        case .noSource: return "这首暂无音源，换一首再试"
        case .identityRejected: return "音源身份不对，已拦下，换一首再试"
        case .decodeFailed: return "收到的数据不完整，稍后重试"
        case .placeholderRejected: return "只拿到提示音，不是这首歌，换一首再试"
        case .encryptedRejected: return "这首歌的音源播不了，换一首再试"
        case .fakeHTTP200: return "这个来源给的不是歌，换一首再试"
        case .permissionDenied: return "权限未开启，去设置里打开再试"
        case .diskFull: return "存储空间不足，清理后再试"
        case .fileMissing: return "文件不见了，点重试重新下载"
        case .verifyFailed: return "这个音源没通过检查，换一首再试"
        case .interrupted: return "下载中断了，点重试继续"
        case .cellularBlocked: return "仅 Wi-Fi 下载已开启，连上 Wi-Fi 再下"
        case .platformUnavailable(let platform):
            return "\(ShareText.displayName(platform)) 暂时用不了，稍后重试"
        case .httpStatus:
            return "服务器暂时没响应，稍后重试"
        case .unknown(let code):
            if code == BiliSeedFailure.unresolved { return "没搜到这首歌的原曲，稍后再试" }
            if code == downloadDuplicateDeleteFailedCode { return downloadDuplicateDeleteFailed }
            if let importMessage = playlistImportMessage(for: code) { return importMessage }
            return "出了点问题，重试一次"
        }
    }

    // MARK: - 歌单导入（IMP；错误码 → 人话唯一路由）

    /// `ImportFailureCode`/`AppFailure.unknown` → 用户可读文案；未知码返 nil（落回通用文案）。
    public static func playlistImportMessage(for code: String) -> String? {
        switch code {
        case ImportFailureCode.linkUnrecognized:
            return "没认出这是哪家的歌单链接（支持 QQ / 网易云 / 酷我 / 酷狗）"
        case ImportFailureCode.shortLinkUnresolved:
            return "这个短链没跳到可识别的歌单页，复制浏览器打开后的长链接再试"
        case ImportFailureCode.platformUnsupported:
            return "暂不支持这个平台的歌单"
        case ImportFailureCode.unavailable:
            return "这个歌单打不开（可能是私密歌单，或链接已失效）"
        case ImportFailureCode.empty:
            return "歌单里没读到歌曲（可能是私密歌单，或链接已失效）"
        case ImportFailureCode.gcidUnresolved:
            return "这个酷狗歌单链接解析不出歌单 id（可能已失效）"
        case ImportFailureCode.busy:
            return "正在导入另一个歌单，稍等一下"
        case ImportFailureCode.storeUnreadable:
            return "本地歌单数据没读出来，请稍后再试或重新导入"
        case ImportFailureCode.rateLimited:
            return "平台暂时限制了请求，过一会儿再试"
        default:
            return nil
        }
    }

    public static func qualityLower(requested: QualityTier, actual: QualityTier) -> String {
        "只有\(actual.displayName)，还要下载吗？"
    }

    /// 下载面板的「选择音质」标题。
    public static let downloadChooseQuality = "选择音质"

    /// 下载面板三档说明（与旧版下载页口径一致，只描述档位特点，不承诺具体体积数字）。
    public static func qualityHint(_ tier: QualityTier) -> String {
        switch tier {
        case .standard: return "兼容性最好，体积最小"
        case .high: return "多数歌曲可获取，体积约无损的三分之一"
        case .lossless: return "FLAC 原样保留，体积最大"
        }
    }

    // MARK: - 识曲（FR-REC-009；字面量只在 JZCore，Features 只引用）

    public static let recognizeOpenSettings = "去设置"
    public static let recognizeNoPermissionTitle = "需要麦克风权限"
    public static let recognizeNoPermissionDetail = "到「设置 → JZ 音乐 → 麦克风」里打开再试。"
    public static let recognizeNoCaptureTitle = "没采到声音"
    public static let recognizeNoCaptureDetail = "麦克风可能被别的 App 占着，再试一次。"
    public static let recognizeTooQuietTitle = "几乎没听到声音"
    public static let recognizeTooQuietDetail = "确认声源还在放、手机是外放（没戴耳机）、音量别太小。"
    public static let recognizeNoMatchTitle = "这次没听出来"
    public static let recognizeNoMatchDetail = "确认声源还在放、手机是外放（没戴耳机）、音量别太小。"
    public static let recognizeChannelFailedTitle = "识别没成功"
    public static let recognizeRetryListen = "再听一次"
    public static let recognizeRetryAgain = "再试一次"

    /// 通道失败详情：直接把可看原因放进去，再给下一步指引。
    public static func recognizeChannelFailedDetail(_ reason: String) -> String {
        let cleaned = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "通道暂时连不上，检查网络后再试一次。" }
        return "\(cleaned)。检查网络后再试一次。"
    }

    /// 单通道失败的用户可读原因（引擎拼 `"酷狗通道：…；网易通道：…"` 用；原始 token 只进诊断）。
    public static func recognizeFailureReason(_ failure: AppFailure) -> String {
        if case .unknown(let code) = failure {
            switch code {
            // K12：识曲通道原因去术语（不出现「指纹/组件/会话/转换/引擎/音频」等内部词）。
            case "recognize-fingerprint-missing": return "识别功能缺失"
            case "recognize-fingerprint-empty": return "识别功能异常"
            case "recognize-fingerprint-failed": return "识别功能异常"
            case "recognize-fingerprint-timeout": return "识别功能反应太慢"
            case "recognize-no-input": return "没有采到声音"
            case "recognize-converter": return "声音处理没成功"
            case "recognize-engine": return "麦克风没启动成功"
            case "recognize-capture-session": return "麦克风被占用"
            case "audio-session-recognize-category": return "麦克风被占用"
            case "audio-session-active": return "麦克风没启动成功"
            case "recognize-kugou-short": return "录音太短"
            case "recognize-kugou-url": return "请求没发出去"
            case "recognize-kugou": return "识别请求没成功"
            case "recognize-netease": return "识别请求没成功"
            default: return message(for: failure)
            }
        }
        return message(for: failure)
    }

    /// 通道失败原因段：`酷狗通道：请求超时，稍后重试`。
    public static func recognizeChannelFailure(_ name: String, _ failure: AppFailure) -> String {
        "\(name)通道：\(recognizeFailureReason(failure))"
    }

    // MARK: - 助眠（FR-SLEEP-008；字面量只在 JZCore，Features/场景只引用）

    public static let sleepOffline = "现在没有网络，先下载才能听"
    public static let sleepSourceUnavailable = "这个环境音暂时取不到，稍后再试"
    public static let sleepStartFailed = "声音没能启动，点一下重试"
    public static let sleepPresetSaveFailed = "组合没保存成功，稍后再试"

    public static func sleepLoadFailed(_ name: String) -> String {
        "「\(name)」没准备好，稍后再试"
    }

    public static func sleepDownloadFailed(_ name: String) -> String {
        "「\(name)」没下载成功，检查网络后再试"
    }

    public static func sleepDownloadPartial(_ name: String) -> String {
        "「\(name)」没下载成功，其余已下载"
    }

    /// 播放/取流失败的用户文案：离线单独说「先下载才能听」；其余不暴露 HTTP/系统错误。
    public static func sleepPlayFailure(_ failure: AppFailure, soundName: String) -> String {
        if failure == .offline { return sleepOffline }
        return sleepLoadFailed(soundName)
    }

    /// 下载失败的用户文案：离线与源失效都归到「没下载成功，检查网络后再试」。
    public static func sleepDownloadFailure(_ failure: AppFailure, soundName: String) -> String {
        _ = failure
        return sleepDownloadFailed(soundName)
    }

    // MARK: - 助眠钢琴（T80；钢琴在线取流/缓存，不下载）

    public static let sleepPianoSourceUnavailable = "钢琴歌单暂时取不到，先听白噪音或稍后再试"
    public static let sleepPianoOffline = "现在没有网络，钢琴曲还没缓存好"
    public static let sleepPianoStartFailed = "钢琴曲没能启动，点一下重试"

    public static func sleepPianoPlayFailure(_ failure: AppFailure) -> String {
        if failure == .offline { return sleepPianoOffline }
        return sleepPianoSourceUnavailable
    }

    // MARK: - UI 调参（仅测试包；G15：失败/保存文案只能在 JZCore）

    public static let tuningEncodeFailed = "参数编码失败"
    public static let tuningSaveFailed = "保存失败：请检查设备存储"

    public static func tuningSaved(_ time: String) -> String {
        "已保存 \(time)（ui-tuning.json）"
    }
}

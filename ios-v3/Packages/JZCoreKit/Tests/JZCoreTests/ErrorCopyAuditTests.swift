import XCTest
@testable import JZCore

/// 错误文案审计（FR-MULTI-007 / K12；与 `docs/dev/v3-M8-error-copy-audit.md` 的 20 条一一对应）。
///
/// 冻结口径：20 条代表文案、无内部术语黑名单、失败类必须含下一步词（重试/稍后/检查网络/去设置/
/// 再试/确认/先下载 等）。
final class ErrorCopyAuditTests: XCTestCase {
    private struct AuditEntry {
        let id: Int
        let category: String
        let text: String
    }

    private let expectedCategories = [
        "离线", "超时", "无源", "身份拒", "下载失败（中断）", "文件丢失", "存储不足", "权限",
        "搜索全平台", "识曲无权限", "太小声", "没听出来", "通道失败", "助眠离线", "源失效",
        "下载失败（助眠）", "导出失败", "未知错误", "平台不可用", "HTTP 状态",
    ]

    /// 子串黑名单（大小写不敏感）：内部协议/系统错误/诊断 token。
    private let englishBlacklist = [
        "http", "url", "json", "timeout", "domain", "nsurl", "avfoundation", "fingerprint",
        "wasm", "token", "rawvalue", "-1009", "code=",
    ]

    /// 中文黑名单：内部实现术语（含 K12 的「指纹组件」「采集会话」「音频转换」与「组件/会话/转换/引擎」）。
    private let chineseBlacklist = [
        "指纹", "组件", "会话", "转换", "引擎", "音频", "服务器返回", "采集会话", "音频转换",
    ]

    private let nextStepMarkers = [
        "重试", "稍后", "检查网络", "去设置", "再试", "确认", "先下载", "换一首", "重新下载", "打开",
    ]

    /// 20 条代表文案：与审计文档表格同序、同类别名。
    private var auditEntries: [AuditEntry] {
        [
            AuditEntry(id: 1, category: "离线", text: FailureCopy.message(for: .offline)),
            AuditEntry(id: 2, category: "超时", text: FailureCopy.message(for: .timeout)),
            AuditEntry(id: 3, category: "无源", text: FailureCopy.message(for: .noSource)),
            AuditEntry(id: 4, category: "身份拒", text: FailureCopy.message(for: .identityRejected)),
            AuditEntry(id: 5, category: "下载失败（中断）", text: FailureCopy.message(for: .interrupted)),
            AuditEntry(id: 6, category: "文件丢失", text: FailureCopy.message(for: .fileMissing)),
            AuditEntry(id: 7, category: "存储不足", text: FailureCopy.message(for: .diskFull)),
            AuditEntry(id: 8, category: "权限", text: FailureCopy.message(for: .permissionDenied(.files))),
            AuditEntry(id: 9, category: "搜索全平台", text: FailureCopy.allPlatformsFailed),
            AuditEntry(id: 10, category: "识曲无权限",
                       text: "\(FailureCopy.recognizeNoPermissionTitle)：\(FailureCopy.recognizeNoPermissionDetail)"),
            AuditEntry(id: 11, category: "太小声",
                       text: "\(FailureCopy.recognizeTooQuietTitle)：\(FailureCopy.recognizeTooQuietDetail)"),
            AuditEntry(id: 12, category: "没听出来",
                       text: "\(FailureCopy.recognizeNoMatchTitle)：\(FailureCopy.recognizeNoMatchDetail)"),
            AuditEntry(id: 13, category: "通道失败",
                       text: FailureCopy.recognizeChannelFailedDetail(
                           FailureCopy.recognizeChannelFailure(
                               "酷狗", .unknown("recognize-fingerprint-missing")))),
            AuditEntry(id: 14, category: "助眠离线", text: FailureCopy.sleepOffline),
            AuditEntry(id: 15, category: "源失效", text: FailureCopy.sleepSourceUnavailable),
            AuditEntry(id: 16, category: "下载失败（助眠）",
                       text: FailureCopy.sleepDownloadFailed("大雨")),
            AuditEntry(id: 17, category: "导出失败", text: FailureCopy.exportDiagnosticsFailed),
            AuditEntry(id: 18, category: "未知错误",
                       text: FailureCopy.message(for: .unknown("audit-unknown"))),
            AuditEntry(id: 19, category: "平台不可用",
                       text: FailureCopy.message(for: .platformUnavailable(.qq))),
            AuditEntry(id: 20, category: "HTTP 状态",
                       text: FailureCopy.message(for: .httpStatus(503))),
        ]
    }

    // MARK: - 20 条代表文案

    func testAuditListCoversTwentyRepresentativeEntriesInFrozenOrder() {
        let entries = auditEntries
        XCTAssertEqual(entries.count, 20, "错误文案审计必须恰好 20 条代表文案")
        XCTAssertEqual(entries.map(\.id), Array(1...20), "审计条号必须是 1...20")
        XCTAssertEqual(entries.map(\.category), expectedCategories,
                       "审计类别与 docs/dev/v3-M8-error-copy-audit.md 必须同序同名")
        for entry in entries {
            XCTAssertFalse(entry.text.isEmpty, "第 \(entry.id) 条（\(entry.category)）文案为空")
        }
    }

    func testNoInternalJargonInRepresentativeCopy() {
        let platformCodes = MusicPlatform.allCases.map(\.rawValue)
        for entry in auditEntries {
            let lowercased = entry.text.lowercased()
            for token in englishBlacklist {
                XCTAssertFalse(lowercased.contains(token),
                               "第 \(entry.id) 条（\(entry.category)）泄露内部 token「\(token)」：\(entry.text)")
            }
            for token in chineseBlacklist {
                XCTAssertFalse(entry.text.contains(token),
                               "第 \(entry.id) 条（\(entry.category)）含内部术语「\(token)」：\(entry.text)")
            }
            for code in platformCodes {
                XCTAssertFalse(entry.text.contains(code),
                               "第 \(entry.id) 条（\(entry.category)）把小写平台码「\(code)」当平台名：\(entry.text)")
            }
        }
    }

    func testEveryRepresentativeFailureGivesNextStep() {
        for entry in auditEntries {
            let hasNextStep = nextStepMarkers.contains { entry.text.contains($0) }
            XCTAssertTrue(hasNextStep,
                          "第 \(entry.id) 条（\(entry.category)）缺少下一步指引：\(entry.text)")
        }
    }

    /// 20 条抽样之外，`.message(for:)` 的其余失败分支也按 FR-MULTI-007 补齐下一步（不出现内部术语）。
    /// 说明：`cellularBlocked` 的「连上 Wi-Fi 再下」是 M5 真机证据引用文案，保持原样；`cancelled` 是用户主动取消，不给下一步。
    func testEveryNonAuditedFailureBranchAlsoGivesNextStep() {
        let failures: [AppFailure] = [
            .offline, .timeout, .noSource, .identityRejected, .decodeFailed,
            .placeholderRejected, .encryptedRejected, .fakeHTTP200,
            .permissionDenied(.microphone), .diskFull, .fileMissing, .verifyFailed,
            .interrupted, .cellularBlocked, .platformUnavailable(.qq), .httpStatus(503),
            .unknown("audit-unknown"), .unknown(BiliSeedFailure.unresolved),
        ]
        let markers = nextStepMarkers + ["再下"]
        for failure in failures {
            let message = FailureCopy.message(for: failure)
            XCTAssertFalse(message.isEmpty)
            XCTAssertTrue(markers.contains { message.contains($0) },
                          "\(failure) 缺少下一步指引：\(message)")
            let lowercased = message.lowercased()
            for token in englishBlacklist {
                XCTAssertFalse(lowercased.contains(token),
                               "\(failure) 文案泄露内部 token「\(token)」：\(message)")
            }
        }
        XCTAssertEqual(FailureCopy.message(for: .cancelled), "已取消", "用户取消不是失败，不加下一步")
        XCTAssertEqual(FailureCopy.message(for: .cellularBlocked),
                       "仅 Wi-Fi 下载已开启，连上 Wi-Fi 再下",
                       "M5 真机证据引用的文案保持原样")
    }

    // MARK: - 专项：平台名 / HTTP 状态 / 导出 / 未知错误 / 识曲原因

    func testPlatformUnavailableUsesShareTextDisplayNameOnly() {
        for platform in MusicPlatform.allCases {
            let display = ShareText.displayName(platform)
            let message = FailureCopy.message(for: .platformUnavailable(platform))
            XCTAssertEqual(message, "\(display) 暂时用不了，稍后重试",
                           "平台不可用必须用 ShareText.displayName（单一来源）：\(platform)")
            XCTAssertTrue(message.hasPrefix(display))
            XCTAssertFalse(message.contains(platform.rawValue),
                           "不能把小写 rawValue 当平台名：\(platform.rawValue) → \(message)")
        }
        XCTAssertEqual(FailureCopy.message(for: .platformUnavailable(.qq)), "QQ音乐 暂时用不了，稍后重试")
        XCTAssertEqual(FailureCopy.message(for: .platformUnavailable(.netease)), "网易云音乐 暂时用不了，稍后重试")
        XCTAssertEqual(FailureCopy.message(for: .platformUnavailable(.kuwo)), "酷我音乐 暂时用不了，稍后重试")
        XCTAssertEqual(FailureCopy.message(for: .platformUnavailable(.kugou)), "酷狗音乐 暂时用不了，稍后重试")
        XCTAssertEqual(FailureCopy.message(for: .platformUnavailable(.local)), "本地文件 暂时用不了，稍后重试")
    }

    func testHTTPStatusDropsCodeAndSaysRetryLater() {
        let message = FailureCopy.message(for: .httpStatus(503))
        XCTAssertEqual(message, "服务器暂时没响应，稍后重试")
        XCTAssertFalse(message.contains("503"))
        XCTAssertFalse(message.contains("服务器返回"))
        XCTAssertNil(message.rangeOfCharacter(from: .decimalDigits),
                     "HTTP 状态文案不应出现数字状态码：\(message)")
        for code in [400, 404, 500, 503, 999] {
            XCTAssertEqual(FailureCopy.message(for: .httpStatus(code)), message,
                           "不同 HTTP 状态码应给同一句人话（code=\(code)）")
        }
    }

    func testExportDiagnosticsCopy() {
        let fileName = "diagnostics-2026-12-11T14-40-00Z.json"
        let done = FailureCopy.exportDiagnosticsDone(fileName)
        XCTAssertTrue(done.contains("已导出"), "成功提示要含「已导出」：\(done)")
        XCTAssertTrue(done.contains("诊断"), "成功提示要含「诊断」：\(done)")
        XCTAssertTrue(done.contains(fileName), "成功提示要点名文件名：\(done)")
        XCTAssertTrue(done.contains("发包的人"), "成功提示要告诉用户下一步：\(done)")
        XCTAssertFalse(done.contains("没成功"), "成功提示不能含「没成功」：\(done)")
        XCTAssertFalse(done.contains("失败"), "成功提示不能含「失败」：\(done)")
        XCTAssertFalse(done.contains("备份"), "诊断导出不是备份：\(done)")

        let failed = FailureCopy.exportDiagnosticsFailed
        XCTAssertEqual(failed, "导出诊断没成功，确认存储空间后再试")
        XCTAssertTrue(failed.contains("诊断"))
        XCTAssertTrue(failed.contains("确认") && failed.contains("再试"),
                      "失败提示要有下一步：\(failed)")
        XCTAssertFalse(failed.contains("已导出"), "失败提示不能冒充成功：\(failed)")
        XCTAssertFalse(failed.contains("备份"), "诊断导出不是备份：\(failed)")
        XCTAssertNotEqual(done, failed)
        XCTAssertNotEqual(FailureCopy.exportFavoritesFailed, failed,
                          "收藏导出与诊断导出提示必须分开（K10）")
        XCTAssertEqual(FailureCopy.exportFavoritesFailed, "导出失败，稍后再试")
        XCTAssertEqual(FailureCopy.exportFavoritesDone("favorites-x.json"),
                       "已导出到「文件 › JZ 音乐 › 诊断」：favorites-x.json")
        XCTAssertNotEqual(FailureCopy.exportFavoritesDone(fileName), done,
                          "同一文件名下两套导出提示不合并")
    }

    func testUnknownFailureNeverEchoesRawTokens() {
        let rawTokens = [
            "NSURLErrorDomain -1009",
            "Error Domain=NSCocoaErrorDomain Code=256",
            "http://example.com/x?url=1&token=abc",
            "fingerprint-failed",
            "wasm-compile",
            "json decode",
            "rawValue=qq",
            "AVFoundation -1009",
        ]
        for token in rawTokens {
            let message = FailureCopy.message(for: .unknown(token))
            XCTAssertEqual(message, "出了点问题，重试一次",
                           "未知错误不应回显内部 token：\(token) → \(message)")
            let lowercased = message.lowercased()
            for banned in englishBlacklist {
                XCTAssertFalse(lowercased.contains(banned),
                               "未知错误文案泄露「\(banned)」：\(message)")
            }
        }
        // B 站种子未命中有专门文案（保留既有语义）。
        XCTAssertEqual(FailureCopy.message(for: .unknown(BiliSeedFailure.unresolved)),
                       "没搜到这首歌的原曲，稍后再试")
    }

    func testRecognizeReasonsArePlainLanguage() {
        let mappings: [(String, String)] = [
            ("recognize-fingerprint-missing", "识别功能缺失"),
            ("recognize-fingerprint-empty", "识别功能异常"),
            ("recognize-fingerprint-failed", "识别功能异常"),
            ("recognize-fingerprint-timeout", "识别功能反应太慢"),
            ("recognize-no-input", "没有采到声音"),
            ("recognize-converter", "声音处理没成功"),
            ("recognize-engine", "麦克风没启动成功"),
            ("recognize-capture-session", "麦克风被占用"),
            ("audio-session-recognize-category", "麦克风被占用"),
            ("audio-session-active", "麦克风没启动成功"),
        ]
        let bannedInReason = ["指纹", "组件", "会话", "转换", "引擎", "音频", "timeout", "fingerprint", "code="]
        for (token, expected) in mappings {
            let reason = FailureCopy.recognizeFailureReason(.unknown(token))
            XCTAssertEqual(reason, expected, "识曲原因不符合 K12：\(token)")
            XCTAssertFalse(reason.isEmpty)
            for banned in bannedInReason {
                XCTAssertFalse(reason.lowercased().contains(banned),
                               "识曲原因含内部术语「\(banned)」：\(reason)")
            }
        }
        // 其余通道原因也用普通人话，不出现“请求地址/失败”等内部说法。
        for token in ["recognize-kugou-short", "recognize-kugou-url", "recognize-kugou", "recognize-netease"] {
            let reason = FailureCopy.recognizeFailureReason(.unknown(token))
            XCTAssertFalse(reason.isEmpty)
            XCTAssertFalse(reason.contains("地址"), "识曲原因不应暴露请求地址术语：\(reason)")
            XCTAssertFalse(reason.contains("失败"), "识曲原因不写“失败”：\(reason)")
            for banned in bannedInReason {
                XCTAssertFalse(reason.lowercased().contains(banned),
                               "识曲原因含内部术语「\(banned)」：\(reason)")
            }
        }
        // 非 unknown 的失败沿用通用文案。
        XCTAssertEqual(FailureCopy.recognizeFailureReason(.timeout), "请求超时，稍后重试")
        XCTAssertEqual(FailureCopy.recognizeFailureReason(.unknown("whatever")), "出了点问题，重试一次")

        // 通道失败整句：原因 + 下一步，无内部术语。
        let full = FailureCopy.recognizeChannelFailedDetail(
            FailureCopy.recognizeChannelFailure("网易", .unknown("recognize-fingerprint-missing")))
        XCTAssertEqual(full, "网易通道：识别功能缺失。检查网络后再试一次。")
        XCTAssertTrue(full.contains("检查网络") && full.contains("再试一次"))
        for banned in bannedInReason {
            XCTAssertFalse(full.lowercased().contains(banned), "通道失败整句含「\(banned)」：\(full)")
        }
    }
}

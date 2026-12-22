import Foundation

/// 下载保存位置 breadcrumb 单一生成器（M8-6 T4；下载页头部、保存位置弹层、设置页共用）。
///
/// 旧版头部显示 `JZ 音乐/Download/Music › Download/Music`（displayName + path 重复），
/// 这里统一成一条：默认 `JZ 音乐 › Download/Music`；自定义目录 `保存位置 › <目录名>`。
/// 依赖 `DownloadSaveLocation` 的便捷重载放在 JZDomain（`DownloadBreadcrumb+Domain.swift`）。
public enum DownloadBreadcrumb {
    public static let defaultText = "JZ 音乐 › Download/Music"

    public static func text(isDefault: Bool, displayName: String) -> String {
        guard !isDefault else { return defaultText }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return "保存位置 › " + (name.isEmpty ? "自定义目录" : name)
    }
}

/// 本地导入用户可见文案唯一出处（M8-6 T4；不改既有 `FailureCopy`）。
///
/// 本文件只放字符串与纯映射，不依赖 JZDomain 的模型：
/// `ImportReport` / `ImportFailureReason` 在 JZDomain 里把 rawValue 传进来，
/// 这样 G15「文案来源唯一」仍然成立，同时不给 JZCore 反向依赖 JZDomain。
public enum LocalImportCopy {
    // MARK: - 页面/分区/按钮

    public static let screenTitle = "导入本地音乐"
    public static let close = "关闭"
    public static let pickerSectionTitle = "选择文件导入"
    public static let pickerButton = "选择文件"
    public static let appFolderTitle = "App 内已有音乐"
    public static let reload = "刷新"
    public static let selectAll = "全选"
    public static let clearSelection = "取消全选"
    public static let searchPlaceholder = "搜索 App 内的歌"
    public static let cancelImport = "取消导入"
    public static let reportTitle = "导入结果"
    public static let searchEmpty = "没有匹配的歌"
    public static let appFolderEmpty = "App 里还没有可认领的音乐。把歌放进「文件 › JZ 音乐」，或从外面用「选择文件」导入。"
    public static let pickerHintPrefix = "从「文件」里挑库外音频（系统会先复制一份进来）；App 内已有的歌请在下方直接全选认领；支持 "
    public static let appFolderHint = "已在本 App 里的歌：全选后点「认领所选」，一次处理完（不复制、不改名、不删原文件）。库外的歌用上面的「选择文件」。"
    public static let claimHint = "就地认领：不复制、不改名、不删原文件"
    public static let claimButtonPrefix = "认领所选"
    public static let importEntryTitle = "导入本地音乐"
    public static let importsMenuTitle = "导入本地音乐"

    public static var supportedExtensionsText: String {
        LocalLibraryPolicies.Import.supportedExtensions.keys.sorted().joined(separator: " / ")
    }

    public static var pickerHint: String {
        pickerHintPrefix + supportedExtensionsText
    }

    public static func claimButtonTitle(count: Int) -> String {
        "\(claimButtonPrefix) \(count) 首"
    }

    public static func appFolderCountTitle(_ count: Int) -> String {
        count > 0 ? "\(appFolderTitle)（\(count) 首待认领）" : appFolderTitle
    }

    // MARK: - 进度

    /// `phase` 用 `ImportProgress.Phase.rawValue`（"acquiring" / "importing"），避免 JZCore 依赖 JZDomain。
    public static func progressText(phase: String, finished: Int, total: Int, currentFileName: String?) -> String {
        let prefix = phase == "acquiring" ? "正在取回" : "正在导入"
        var text = "\(prefix) \(finished) / \(total)"
        if let name = currentFileName, !name.isEmpty {
            text += " · " + name
        }
        return text
    }

    public static func progressAccessibilityText(_ text: String) -> String { text }

    // MARK: - 选择器

    /// 选择器失败（AppFailure）；取消不调用本函数、不报错。
    public static func pickerFailureMessage(_ failure: AppFailure) -> String {
        if case .unknown(let code) = failure {
            switch code {
            case "import-picker-unavailable":
                return "文件选择器没有接好（选择器未配置）。请改用下方「App 内已有音乐」，或稍后重试。"
            case "import-picker-present-failed":
                return "没能打开文件选择器（当前界面被占用）。请稍后重试，或改用下方「App 内已有音乐」。"
            case "import-picker-no-presenter":
                return "没能打开文件选择器（找不到窗口）。请稍后重试。"
            default:
                return "没能打开文件选择器。请重试；仍不行改用下方「App 内已有音乐」。"
            }
        }
        return "没能打开文件选择器：\(FailureCopy.message(for: failure))"
    }

    // MARK: - 失败原因（key = ImportFailureReason.rawValue）

    public static let failureOrder: [String] = [
        "unsupportedType", "tooLarge", "unreadable", "readFailed",
        "permissionDenied", "notDownloaded", "tempExpired", "batchOverflow",
        "diskFull", "storageFailed", "busy", "duplicate"
    ]

    public static func failureTitle(_ reason: String) -> String {
        switch reason {
        case "unsupportedType": return "不支持的格式"
        case "tooLarge": return "文件太大"
        case "unreadable": return "读不了这个文件"
        case "readFailed": return "读不了标签/文件内容"
        case "permissionDenied": return "没有读取权限"
        case "notDownloaded": return "iCloud 还没下载到本机"
        case "tempExpired": return "文件已不在原位置"
        case "batchOverflow": return "超出了处理上限"
        case "diskFull": return "存储空间不足"
        case "storageFailed": return "写不进 App 目录"
        case "busy": return "正在导入中"
        case "duplicate": return "已经在列表里"
        default: return "其他失败"
        }
    }

    public static func failureNextStep(_ reason: String) -> String {
        switch reason {
        case "unsupportedType":
            return "iOS 不能播放这个格式；支持 \(supportedExtensionsText)。换文件或先转码。"
        case "tooLarge":
            return "单个文件上限 200MB；换小一点的音频。"
        case "unreadable":
            return "文件可能没下载完、已损坏或已被移走；重新选或换一份。"
        case "readFailed":
            return "文件可能损坏或标签异常；换一份或修复后再试。"
        case "permissionDenied":
            return "在「文件」里长按 → 共享/存储到「我的 iPhone」，或另存后再选。"
        case "notDownloaded":
            return "先在「文件」里打开一次，等它下载到本机再导入。"
        case "tempExpired":
            return "在「文件」里确认文件还在，或重新选择（已导入的会跳过）。"
        case "batchOverflow":
            return "重新选择剩下的文件再试（已导入的会跳过）。"
        case "diskFull":
            return "清理空间后重试；已导入的保留。"
        case "storageFailed":
            return "重试一次；仍失败请导出诊断发来。"
        case "busy":
            return "等当前这一批完成再操作。"
        case "duplicate":
            return "无需处理。"
        default:
            return "重试一次；仍失败请导出诊断发来。"
        }
    }

    public static func failureLine(fileName: String, reason: String, detail: String? = nil) -> String {
        let base = fileName.isEmpty ? "（未命名）" : fileName
        let head = base + " · " + failureTitle(reason)
        if let detail, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return head + "（" + detail + "）"
        }
        return head
    }

    // MARK: - 报告（JZDomain 的 ImportReport 传 rawValue 进来）

    public struct ImportFailureEntry: Equatable, Sendable {
        public let fileName: String
        public let reason: String
        public let detail: String?

        public init(fileName: String, reason: String, detail: String? = nil) {
            self.fileName = fileName
            self.reason = reason
            self.detail = detail
        }
    }

    public struct ImportFailureGroup: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let nextStep: String
        public let entries: [ImportFailureEntry]

        public init(id: String, title: String, nextStep: String, entries: [ImportFailureEntry]) {
            self.id = id
            self.title = title
            self.nextStep = nextStep
            self.entries = entries
        }
    }

    public static func failureGroups(_ entries: [ImportFailureEntry]) -> [ImportFailureGroup] {
        var buckets: [String: [ImportFailureEntry]] = [:]
        var order: [String] = []
        for entry in entries {
            let key = failureOrder.contains(entry.reason) ? entry.reason : "other"
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key, default: []].append(entry)
        }
        let orderedKeys = failureOrder.filter { buckets[$0] != nil } + (buckets["other"] != nil ? ["other"] : [])
        return orderedKeys.map { key in
            let items = buckets[key] ?? []
            let title = (key == "other" ? "其他失败" : failureTitle(key)) + "（\(items.count)）"
            return ImportFailureGroup(id: key, title: title,
                                      nextStep: key == "other" ? failureNextStep("other") : failureNextStep(key),
                                      entries: items)
        }
    }

    public static func reportSummary(imported: Int,
                                     duplicates: Int,
                                     entries: [ImportFailureEntry],
                                     cancelled: Bool,
                                     missedCount: Int = 0,
                                     overflowCount: Int = 0) -> String {
        if cancelled {
            return "已取消（导入完成 \(imported) 首）"
        }
        let tempExpired = entries.filter { $0.reason == "tempExpired" }.count
        let missed = max(0, missedCount)
        let overflow = entries.filter { $0.reason == "batchOverflow" }.count + max(0, overflowCount)
        let otherFailures = entries.filter { $0.reason != "tempExpired" && $0.reason != "batchOverflow" }.count
        var parts: [String] = []
        if imported > 0 { parts.append("导入 \(imported) 首") }
        if duplicates > 0 { parts.append("跳过重复 \(duplicates) 首") }
        if tempExpired > 0 { parts.append("文件已不在原位置 \(tempExpired) 首") }
        if missed > 0 { parts.append("未处理 \(missed) 首") }
        if overflow > 0 { parts.append("超出上限 \(overflow) 首") }
        if otherFailures > 0 { parts.append("失败 \(otherFailures) 首") }
        return parts.isEmpty ? "没有可导入的文件" : parts.joined(separator: "，")
    }

    public static func missedNotice(count: Int, abortedEarly: Bool) -> String {
        if abortedEarly {
            return "还有 \(count) 首没有处理完（导入已提前停止）；已处理的保留，请重新选择这 \(count) 首再试。"
        }
        return "还有 \(count) 首没有处理完；已处理的保留，请重新选择这 \(count) 首再试。"
    }

    public static func overflowNotice(count: Int) -> String {
        "还有 \(count) 首没有处理，请重新选择这些文件。"
    }

    public static let cancelledNotice = "已停止导入：已导入的保留在下载列表，没处理的可以重新选择。"
    public static let busyMessage = "正在导入中，等这一批完成再操作。"
    public static let emptyStateCTA = "导入本地音乐"
    public static let emptyStateHint = "在播放页或搜索结果里点下载；已有本地音乐可以直接导入（App 内已有的会就地认领，不复制、不改名）。"
}

public extension AppFailure {
    /// 给导入/选择器用的稳定 code；不参与业务分支，只用于文案与日志。
    var importLogCode: String {
        switch self {
        case .unknown(let code): return code
        case .cancelled: return "cancelled"
        case .fileMissing: return "file-missing"
        case .permissionDenied: return "permission-denied"
        case .diskFull: return "disk-full"
        default: return "other"
        }
    }
}

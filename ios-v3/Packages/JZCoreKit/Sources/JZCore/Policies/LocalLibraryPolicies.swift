import Foundation

/// 本地导入 / 标签写回规则（数字只在这里出现一次，G01）。
///
/// 口径来源：架构 §4.12（本地导入与写回）、需求 FR-LIB-001~008 / FR-DATA-004。
/// 纯规则，无 I/O：导入引擎、写回闸门、UI 文案都读这里。
public enum LocalLibraryPolicies {
    /// 导入（FR-LIB-001）
    public enum Import {
        /// 能导入的容器（扩展名 → 容器）。与 `StreamPolicies.playableContainers` 对齐：
        /// mp3 / m4a / aac / flac / wav。ape / ogg 等 iOS 没有解码器，按旧版明确拒绝并提示。
        /// 旧版还支持 m4b/aiff/caf/alac，但 v3 `AudioContainer`/可播表没有它们，登记为缺口（见审计 §9）。
        public static let supportedExtensions: [String: AudioContainer] = [
            "mp3": .mp3,
            "m4a": .m4a,
            "aac": .aac,
            "flac": .flac,
            "wav": .wav
        ]
        /// 明确不支持（旧版 `knownUnsupported`）：不是「认不出」，而是 iOS 不能播，提示要说清。
        public static let undecodableExtensions: Set<String> = [
            "ape", "ogg", "wma", "dsf", "dff", "opus", "wv", "tta", "tak"
        ]
        /// 导入暂存目录（相对 Documents；取消/失败清这里，正式目录不残留，FR-LIB-001）
        public static let stagingDirectory = "Cache/ImportStaging"
        /// 抢取阶段预算（秒）：系统选择器 asCopy:true 的临时副本约 1 分钟被清（旧版 v2.4.51 实测第 59 秒）。
        public static let grabBudget: TimeInterval = 40
        /// 连续多少个 ENOENT 就认定临时副本已被系统清掉，停止空转（旧版 ImportGrabRules 同口径）。
        public static let consecutiveMissingAbort = 5
        /// 不设单批数量上限：picker URL 一律先抢进 staging；一次操作处理到完成或用户取消为止。
        /// Cocoa 的「不存在」错误码：NSFileNoSuchFileError(4) / NSFileReadNoSuchFileError(260)
        public static let noSuchFileCodes: Set<Int> = [4, 260]
        /// 单文件体积上限（超过就不认；与下载同一条线，防把视频当歌导进来）
        public static let maxFileBytes: Int64 = 200 * 1024 * 1024

        public static func shouldStopGrabbing(elapsed: TimeInterval, consecutiveMissing: Int) -> Bool {
            elapsed >= grabBudget || consecutiveMissing >= consecutiveMissingAbort
        }

        /// 选择器写进 Documents/Inbox 或 App tmp 的副本才可清理；Download_backup / 用户 Documents 文件绝不匹配。
        public static func isPickerStagingCopy(_ url: URL, documentsURL: URL, temporaryURL: URL) -> Bool {
            let path = canonicalPath(url)
            let inboxPrefix = canonicalPath(documentsURL) + "/Inbox/"
            if path.hasPrefix(inboxPrefix) { return true }
            let tmp = canonicalPath(temporaryURL)
            guard !tmp.isEmpty else { return false }
            return path.hasPrefix(tmp.hasSuffix("/") ? tmp : tmp + "/")
        }

        /// 系统文件选择器 `asCopy:true` 的临时副本目录（T43）：`tmp/<bundle-id>-Inbox/` 与 `Documents/Inbox/`。
        /// iOS 把选中的文件按**原文件名**复制进这些目录；上一次失败/取消/中断留下的同名副本会让系统
        /// 再次选择同名文件时不再回调（真机 2026-12-27：12-24 遗留 98 个副本 → 690 首/单首都无 callback）。
        public static func pickerInboxDirectories(temporaryURL: URL, documentsURL: URL) -> [URL] {
            let fm = FileManager.default
            var entries: [URL] = []
            do {
                entries = try fm.contentsOfDirectory(at: temporaryURL,
                                                     includingPropertiesForKeys: [.isDirectoryKey])
            } catch {
                // tmp 目录读取失败（例如容器尚未建好）：当作没有额外 Inbox，仍清 Documents/Inbox。
                entries = []
            }
            var out: [URL] = entries
                .filter { $0.lastPathComponent.hasSuffix("-Inbox") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            out.append(documentsURL.appendingPathComponent("Inbox", isDirectory: true))
            return out
        }

        /// 清空选择器临时副本目录（present 之前调用；只删这些临时目录里的文件，源文件不动）。返回删除个数。
        @discardableResult
        public static func clearPickerInboxes(temporaryURL: URL, documentsURL: URL) -> Int {
            let fm = FileManager.default
            var removed = 0
            for dir in pickerInboxDirectories(temporaryURL: temporaryURL, documentsURL: documentsURL) {
                var children: [URL] = []
                do {
                    children = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                } catch {
                    // 目录不存在或不可读 = 没有可清的临时副本。
                    children = []
                }
                for child in children {
                    do {
                        try fm.removeItem(at: child)
                        removed += 1
                    } catch {
                        // 单个副本删不掉（被占用等）不拦后续副本与本次导入；计数只算真的删掉的。
                        continue
                    }
                }
            }
            return removed
        }

        private static func canonicalPath(_ url: URL) -> String {
            url.standardizedFileURL.resolvingSymlinksInPath().path
        }

        /// 真正的 ENOENT 判定：按 domain/code，不看系统本地化文案（旧版 `ImportGrabRules` 同口径）。
        public static func isMissingFile(domain: String, code: Int) -> Bool {
            domain == NSCocoaErrorDomain && noSuchFileCodes.contains(code)
        }

        /// EACCES / 无权限（NSFileReadNoPermissionError = 257）。
        public static func isPermissionDenied(domain: String, code: Int) -> Bool {
            domain == NSCocoaErrorDomain && (code == 257 || code == 258)
        }

        /// 写盘空间不足。
        public static func isOutOfSpace(domain: String, code: Int) -> Bool {
            domain == NSCocoaErrorDomain && (code == 640 || code == 642)
        }

        /// 给不支持的文件一个准确细节（ape/ogg 是 iOS 不能播，不是「不认识」）。
        public static func unsupportedDetail(forFileName fileName: String) -> String {
            let ext = (fileName as NSString).pathExtension.lowercased()
            if undecodableExtensions.contains(ext) {
                return "\(ext) 在 iOS 上没有解码器，不能播放"
            }
            return ext.isEmpty ? "没有扩展名，认不出格式" : "不支持的扩展名 .\(ext)"
        }

        /// 文件名兜底（标签缺失时）：旧版「歌手 - 歌名」口径；去掉前导曲目号，统一分隔符。
        /// 返回 `guessed = true`，调用方必须把它当兜底而非真值（旧 f93a0f19 教训）。
        public struct FilenameGuess: Equatable, Sendable {
            public let title: String
            public let artist: String
            public let guessed: Bool
        }

        public static func parseFileName(_ rawName: String) -> FilenameGuess {
            var s = (rawName as NSString).deletingPathExtension
            s = strippingTrackNumber(s)
            s = s.replacingOccurrences(of: "（", with: "(").replacingOccurrences(of: "）", with: ")")
            let separators = [" - ", " – ", " — ", " _ ", "－", "—", "–"]
            for sep in separators where s.contains(sep) {
                let parts = s.components(separatedBy: sep)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if parts.count >= 2 {
                    return FilenameGuess(title: parts.dropFirst().joined(separator: " "),
                                         artist: parts[0], guessed: true)
                }
            }
            return FilenameGuess(title: s.trimmingCharacters(in: .whitespaces), artist: "", guessed: true)
        }

        private static func strippingTrackNumber(_ raw: String) -> String {
            var out = raw
            var i = out.startIndex
            var digits = 0
            while i < out.endIndex, out[i].isNumber { digits += 1; i = out.index(after: i) }
            guard digits > 0, digits <= 3, i < out.endIndex else { return raw }
            var j = i
            var seps = 0
            while j < out.endIndex, " -_.、．·".contains(out[j]) { seps += 1; j = out.index(after: j) }
            guard seps >= 1 else { return raw }
            out = String(out[j...])
            return out.trimmingCharacters(in: .whitespaces)
        }

        public static func container(forFileName fileName: String) -> AudioContainer? {
            let ext = (fileName as NSString).pathExtension.lowercased()
            return supportedExtensions[ext]
        }

        public static func isSupported(fileName: String) -> Bool {
            container(forFileName: fileName) != nil
        }

        /// 标签里的歌手串 → 歌手数组（导入、补全、去重三处共用这一份切分，不各写一套）。
        public static func splitArtists(_ raw: String?) -> [String] {
            guard let raw else { return [] }
            let separators = CharacterSet(charactersIn: "/、&,，;；")
            return raw.components(separatedBy: separators)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        /// 读不到歌手时的占位（列表不留空一列）
        public static let unknownArtist = "未知歌手"
        /// 重名时序号从几开始（首个冲突 → `歌手 - 歌名 2.mp3`）
        public static let duplicateNameStartIndex = 2
        /// 重名序号与原名之间的分隔
        public static let duplicateNameSeparator = " "

        /// 导入记录的歌手数组：标签切分后至少一个（空 → 占位歌手）。
        public static func importedArtists(_ raw: String?) -> [String] {
            let parts = splitArtists(raw)
            return parts.isEmpty ? [unknownArtist] : parts
        }

        /// 名字冲突时的下一个候选（`歌手 - 歌名.mp3` + 2 → `歌手 - 歌名 2.mp3`）。
        public static func indexedFileName(_ fileName: String, index: Int) -> String {
            let stem = (fileName as NSString).deletingPathExtension
            let ext = (fileName as NSString).pathExtension
            let name = "\(stem)\(duplicateNameSeparator)\(index)"
            return ext.isEmpty ? name : "\(name).\(ext)"
        }
    }

    /// 标签写回（FR-LIB-005/006）
    public enum Writeback {
        /// 能原地写标签帧的容器（音频体一字节不改）
        public static let inPlaceContainers: Set<AudioContainer> = [.mp3, .flac, .m4a]
        /// 只写旁车的容器（不假装成功）
        public static let sidecarOnlyContainers: Set<AudioContainer> = [.wav, .ogg, .ape, .aac, .unknown]

        public static func canWriteInPlace(_ container: AudioContainer) -> Bool {
            inPlaceContainers.contains(container)
        }

        /// 自动回填封面（写入旁车/内嵌）时的边长上限；走唯一图片管线 RemoteImageLoading
        public static let autoFillCoverMaxPixel = 1024

        /// 写完回读：逐字段比较，任何一项不一致 = 失败（自报成功不算）
        public static let readBackFields: [String] = ["title", "artist", "album", "lyrics"]

        /// 旁车文件名基准（去掉音频扩展名）：`歌手 - 歌名`
        public static func sidecarBaseName(forFileName fileName: String) -> String {
            (fileName as NSString).deletingPathExtension
        }

        public static func coverSidecarPath(forFileName fileName: String) -> String {
            DownloadPolicies.coverDirectory + "/" + sidecarBaseName(forFileName: fileName) + ".jpg"
        }

        public static func lyricsSidecarPath(forFileName fileName: String) -> String {
            DownloadPolicies.lyricsDirectory + "/" + sidecarBaseName(forFileName: fileName) + ".lrc"
        }
    }

    /// 元数据补全队列（FR-LIB-002：有状态、有预算、有失败上限，不是常驻重跑）
    public enum Completion {
        /// 单条任务的失败次数上限，到了就 failed（不再自动重试）
        public static let maxAttempts = 3
        /// 一轮补全最多处理多少条（每次启动/每次手动触发都受这个预算约束）
        public static let perRunBudget = 20
        /// 队列条数上限（超过就丢最旧的 done，pending 优先保留）
        public static let maxQueue = 500
        /// 补全搜索取几条候选来判身份
        public static let matchCandidateLimit = 10
        /// 补全队列的唯一落盘位置（架构 §6.2：Data/MetadataQueue.json）
        public static let queuePath = "Data/MetadataQueue.json"
    }

    /// 对齐检查（FR-LIB-004）：逐字段 一致 / 不一致 / 缺失 / 空
    public enum Alignment {
        /// 参与对齐的字段（顺序即 UI 顺序；编辑、锁定、对齐三处共用这一份定义）
        public enum Field: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
            case title
            case artist
            case album
            case cover
            case lyrics
            case duration

            public var displayName: String {
                switch self {
                case .title: return "歌名"
                case .artist: return "歌手"
                case .album: return "专辑"
                case .cover: return "封面"
                case .lyrics: return "歌词"
                case .duration: return "时长"
                }
            }

            /// 歌名必填（FR-LIB-003）
            public var isRequired: Bool { self == .title }
        }

        /// 逐字段状态
        public enum State: String, Codable, Sendable, Equatable, CaseIterable {
            case equal
            case different
            case missing
            case empty

            public var displayName: String {
                switch self {
                case .equal: return "一致"
                case .different: return "不一致"
                case .missing: return "缺失"
                case .empty: return "空"
                }
            }
        }

        /// 参与对齐的字段（顺序即 UI 顺序）
        public static let fields: [Field] = Field.allCases

        /// 单字段判定：record = 列表侧（下载记录里的值），file = 文件里读到的值
        public static func judge(record: String?, file: String?) -> State {
            let trimmedFile = file?.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedRecord = record?.trimmingCharacters(in: .whitespacesAndNewlines)
            switch (trimmedRecord?.isEmpty == false ? trimmedRecord : nil,
                    trimmedFile?.isEmpty == false ? trimmedFile : nil) {
            case (nil, nil):
                return .empty
            case (.some, nil):
                return .missing
            case (nil, .some):
                return .different
            case (.some(let r), .some(let f)):
                return r == f ? .equal : .different
            }
        }
    }

    /// 本地文件列表口径：导入的曲目进下载记录（唯一列表真值源），不另建列表文件。
    public enum Records {
        /// 导入曲目在记录里的文件名前缀（`歌手 - 歌名.ext` 由 RecordNaming 生成）
        public static let importedOrigin = AudioOrigin.localFile.rawValue
    }

    /// 存储自检（FR-DATA-004）：检查哪些目录、什么算「垃圾」
    public enum StorageAudit {
        /// 受检目录（相对 Documents）
        public static let auditedDirectories: [String] = [
            "Download/Music",
            "Download/Cover",
            "Download/Lyrics",
            "Cache/Audio",
            "Cache/Cover",
            "Cache/Lyrics",
            "Cache/ImportStaging",
            "Data/Backup",
            ".Trash"
        ]
        /// 清理前必须二次确认的类型（都不可逆）
        public static let confirmationRequired: [String] = ["orphans", "trash", "staging", "tmp"]
        /// 建议清理的孤儿文件最小体积（太小的残留不值得弹窗打扰）
        public static let orphanMinBytes: Int64 = 1_048_576
    }
}

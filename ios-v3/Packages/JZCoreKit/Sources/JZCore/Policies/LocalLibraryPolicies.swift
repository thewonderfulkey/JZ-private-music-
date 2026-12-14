import Foundation

/// 本地导入 / 标签写回规则（数字只在这里出现一次，G01）。
///
/// 口径来源：架构 §4.12（本地导入与写回）、需求 FR-LIB-001~008 / FR-DATA-004。
/// 纯规则，无 I/O：导入引擎、写回闸门、UI 文案都读这里。
public enum LocalLibraryPolicies {
    /// 导入（FR-LIB-001）
    public enum Import {
        /// 能导入的容器（扩展名 → 容器）。不在表里 = 不认，导入时报「不支持的文件」。
        public static let supportedExtensions: [String: AudioContainer] = [
            "mp3": .mp3,
            "m4a": .m4a,
            "aac": .m4a,
            "flac": .flac,
            "wav": .wav,
            "ape": .ape,
            "ogg": .ogg
        ]
        /// 导入暂存目录（相对 Documents；取消/失败清这里，正式目录不残留，FR-LIB-001）
        public static let stagingDirectory = "Cache/ImportStaging"
        /// 单批最多选多少个文件
        public static let maxFilesPerBatch = 200
        /// 单文件体积上限（超过就不认；与下载同一条线，防把视频当歌导进来）
        public static let maxFileBytes: Int64 = 200 * 1024 * 1024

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

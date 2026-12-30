import Foundation
import JZCore

public enum TagContainerEditOutcome: Equatable, Sendable {
    /// 新的完整文件字节（标签帧/块已替换，音频体逐字节保留）
    case rewritten(Data)
    /// 这个容器不支持原地写标签（只写旁车）
    case sidecarOnly
    /// 解析/重建失败（原因给平台层映射成用户可见失败；不抛异常）
    case failed(String)
}

/// 纯逻辑的容器标签编辑：MP3(ID3v2) / FLAC(VorbisComment+PICTURE) / M4A(ilst)。
///
/// 三个方法都是纯函数：进来完整文件字节，出去新字节或失败，不碰文件系统。
public enum TagContainerEditor {
    private static let sniffPrefixBytes = 4096

    public static func sniffContainer(_ data: Data) -> AudioContainer {
        StreamVerifier.sniffContainer(head: Array(data.prefix(sniffPrefixBytes)))
    }

    public static func rewrite(_ data: Data, fields: TagFieldSet) -> TagContainerEditOutcome {
        switch sniffContainer(data) {
        case .mp3:
            return MP3TagContainer.rewrite(data, fields: fields)
        case .flac:
            return FLACTagContainer.rewrite(data, fields: fields)
        case .m4a:
            return MP4TagContainer.rewrite(data, fields: fields)
        case .wav, .ogg, .ape, .aac, .unknown:
            return .sidecarOnly
        }
    }

    /// 一次读标 + 封面字节（M8-6 T4：导入读标走自有解析器，不再只依赖 AVFoundation）。
    public struct TagReadDetails: Equatable, Sendable {
        public let facts: LocalFileFacts
        public let cover: Data?
    }

    /// 容器判定：优先信文件头嗅探（改后缀也能认），嗅探不出时退回扩展名给的容器。
    public static func resolvedContainer(_ data: Data,
                                         fallback: AudioContainer? = nil) -> AudioContainer {
        let sniffed = sniffContainer(data)
        if sniffed != .unknown { return sniffed }
        return fallback ?? .unknown
    }

    public static func readDetails(_ data: Data,
                                   container: AudioContainer? = nil) -> TagReadDetails {
        let resolved = resolvedContainer(data, fallback: container)
        switch resolved {
        case .mp3:
            let fields = MP3TagContainer.read(data)
            return TagReadDetails(facts: facts(fields, container: .mp3), cover: fields.cover)
        case .flac:
            let fields = FLACTagContainer.read(data)
            return TagReadDetails(facts: facts(fields, container: .flac), cover: fields.cover)
        case .m4a:
            let fields = MP4TagContainer.read(data)
            return TagReadDetails(facts: facts(fields, container: .m4a), cover: fields.cover)
        case .wav, .ogg, .ape, .aac:
            return TagReadDetails(facts: LocalFileFacts(container: resolved), cover: nil)
        case .unknown:
            return TagReadDetails(facts: LocalFileFacts(container: .unknown, unreadable: true), cover: nil)
        }
    }

    public static func coverData(_ data: Data, container: AudioContainer? = nil) -> Data? {
        readDetails(data, container: container).cover
    }

    public static func readFacts(_ data: Data,
                                 container: AudioContainer? = nil) -> LocalFileFacts {
        readDetails(data, container: container).facts
    }

    public static func audioBodyRange(_ data: Data,
                                      container: AudioContainer) -> Range<Int>? {
        switch container {
        case .mp3:
            return MP3TagContainer.audioBodyRange(data)
        case .flac:
            return FLACTagContainer.audioBodyRange(data)
        case .m4a:
            return MP4TagContainer.audioBodyRange(data)
        case .wav, .ogg, .ape, .aac, .unknown:
            return nil
        }
    }

    static func audioBodyUnchanged(_ original: Data, _ rewritten: Data,
                                   container: AudioContainer) -> Bool {
        guard let before = audioBodyRange(original, container: container),
              let after = audioBodyRange(rewritten, container: container) else {
            return false
        }
        return TagBytes.equalSlice(original, before, rewritten, after)
    }

    static func facts(_ parsed: TagFileFields, container: AudioContainer) -> LocalFileFacts {
        LocalFileFacts(title: parsed.title, artist: parsed.artist, album: parsed.album,
                       lyrics: parsed.lyrics, genre: parsed.genre, year: parsed.year,
                       duration: parsed.duration,
                       hasCover: !(parsed.cover?.isEmpty ?? true),
                       container: container, unreadable: parsed.unreadable)
    }
}

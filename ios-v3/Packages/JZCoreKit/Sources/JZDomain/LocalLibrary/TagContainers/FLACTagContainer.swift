import Foundation
import JZCore

/// FLAC：STREAMINFO 原样、VORBIS_COMMENT/PICTURE 替换、metadata 块链之后的音频帧原样。
enum FLACTagContainer {
    private static let defaultVendor = "JZ Music"

    static func audioBodyRange(_ data: Data) -> Range<Int>? {
        guard let layout = FLACTagCodec.parse(data) else { return nil }
        guard layout.audioStart <= data.count else { return nil }
        return layout.audioStart..<data.count
    }

    static func read(_ data: Data) -> TagFileFields {
        guard let layout = FLACTagCodec.parse(data),
              let streamInfo = FLACTagCodec.streamInfo(layout) else {
            return TagFileFields(unreadable: true)
        }
        var fields = TagFileFields()
        fields.duration = FLACTagCodec.duration(streamInfo)
        var coverFallback: Data?
        var commentLoaded = false
        for block in layout.blocks {
            switch block.type {
            case 4 where !commentLoaded:
                guard let parsed = FLACTagCodec.comments(block.payload) else { continue }
                commentLoaded = true
                apply(parsed.pairs, to: &fields)
            case 6:
                guard let picture = FLACTagCodec.picture(block.payload) else { continue }
                if picture.type == FLACTagCodec.frontCoverType {
                    if fields.cover == nil { fields.cover = picture.data }
                } else if coverFallback == nil {
                    coverFallback = picture.data
                }
            default:
                break
            }
        }
        if fields.cover == nil { fields.cover = coverFallback }
        return fields
    }

    static func rewrite(_ data: Data, fields: TagFieldSet) -> TagContainerEditOutcome {
        guard fields.hasWritableTags else { return .rewritten(data) }
        guard let layout = FLACTagCodec.parse(data),
              let streamInfo = FLACTagCodec.streamInfo(layout) else {
            return .failed("FLAC 元数据块链损坏")
        }
        let wantsCover = !(fields.coverData?.isEmpty ?? true)
        let replacedKeys = FLACTagCodec.commentKey(for: fields)
        var vendor = defaultVendor
        var existingPairs: [FLACComment] = []
        var commentLoaded = false
        var keptBlocks: [FLACBlock] = [FLACBlock(type: FLACTagCodec.streamInfoType,
                                                 payload: streamInfo)]
        for block in layout.blocks where block.type != FLACTagCodec.streamInfoType {
            switch block.type {
            case 4:
                guard !commentLoaded else { continue }
                commentLoaded = true
                guard let parsed = FLACTagCodec.comments(block.payload) else {
                    return .failed("FLAC VORBIS_COMMENT 解析失败")
                }
                existingPairs = parsed.pairs
                if !parsed.vendor.isEmpty { vendor = parsed.vendor }
            case 6:
                if wantsCover, FLACTagCodec.isFrontCover(block.payload) { continue }
                keptBlocks.append(block)
            default:
                keptBlocks.append(block)
            }
        }
        var pairs = existingPairs.filter { !replacedKeys.contains($0.key.uppercased()) }
        appendManagedComments(fields, to: &pairs)
        guard let comment = FLACTagCodec.vorbisComment(vendor: vendor, pairs: pairs) else {
            return .failed("FLAC VORBIS_COMMENT 过大")
        }
        keptBlocks.append(FLACBlock(type: FLACTagCodec.commentType, payload: comment))
        if wantsCover, let cover = fields.coverData {
            guard let picture = FLACTagCodec.pictureBlock(cover) else {
                return .failed("FLAC 封面块编码失败")
            }
            keptBlocks.append(FLACBlock(type: FLACTagCodec.pictureType, payload: picture))
        }
        guard let metadata = metadataBytes(keptBlocks) else {
            return .failed("FLAC 元数据块过大")
        }
        guard let audio = TagBytes.slice(data, layout.audioStart..<data.count) else {
            return .failed("FLAC 音频帧读取失败")
        }
        var output = metadata
        output.append(audio)
        return .rewritten(output)
    }

    private static func apply(_ pairs: [FLACComment], to fields: inout TagFileFields) {
        for pair in pairs {
            switch pair.key.uppercased() {
            case "TITLE":
                if fields.title == nil { fields.title = TagBytes.cleanTextField(pair.value) }
            case "ARTIST":
                if fields.artist == nil { fields.artist = TagBytes.cleanTextField(pair.value) }
            case "ALBUM":
                if fields.album == nil { fields.album = TagBytes.cleanTextField(pair.value) }
            case "LYRICS", "UNSYNCEDLYRICS":
                if fields.lyrics == nil { fields.lyrics = TagBytes.cleanTextField(pair.value) }
            case "GENRE":
                if fields.genre == nil { fields.genre = TagBytes.cleanTextField(pair.value) }
            case "DATE", "YEAR":
                if fields.year == nil { fields.year = GenreVocabulary.year(in: pair.value) }
            default:
                break
            }
        }
    }

    private static func appendManagedComments(_ fields: TagFieldSet,
                                              to pairs: inout [FLACComment]) {
        if let title = TagBytes.nullFree(fields.title) {
            pairs.append(FLACComment(key: "TITLE", value: title))
        }
        if let artist = TagBytes.nullFree(fields.artist) {
            pairs.append(FLACComment(key: "ARTIST", value: artist))
        }
        if let album = TagBytes.nullFree(fields.album) {
            pairs.append(FLACComment(key: "ALBUM", value: album))
        }
        if let lyrics = TagBytes.nullFree(fields.lyrics) {
            pairs.append(FLACComment(key: "LYRICS", value: lyrics))
        }
    }

    private static func metadataBytes(_ blocks: [FLACBlock]) -> Data? {
        var out = Data("fLaC".utf8)
        for (index, block) in blocks.enumerated() {
            guard block.type >= 0, block.type <= 0x7F,
                  block.payload.count <= 0x0FFF_FFFF else { return nil }
            let isLast = index == blocks.count - 1
            out.append(UInt8((isLast ? 0x80 : 0x00) | UInt8(block.type & 0x7F)))
            TagBytes.appendBE24(block.payload.count, to: &out)
            out.append(block.payload)
        }
        return out
    }
}

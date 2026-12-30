import Foundation
import JZCore

/// MP3：ID3v2.3/v2.4 标签重写 + 原始音频帧 + ID3v1 尾巴原样保留。
enum MP3TagContainer {
    private static let id3v1Length = 128

    static func audioBodyRange(_ data: Data) -> Range<Int>? {
        var start = 0
        if ID3TagCodec.isTag(data) {
            guard let tag = ID3TagCodec.parse(data) else { return nil }
            start = tag.totalLength
        }
        var end = data.count
        if hasID3v1(data) { end -= id3v1Length }
        guard start <= end else { return nil }
        return start..<end
    }

    static func read(_ data: Data) -> TagFileFields {
        guard let body = audioBodyRange(data) else {
            return TagFileFields(unreadable: true)
        }
        var fields = TagFileFields()
        if let tag = ID3TagCodec.parse(data), let frames = tag.frames {
            fields.title = ID3TagCodec.firstText(frames, id: "TIT2")
            fields.artist = ID3TagCodec.firstText(frames, id: "TPE1")
            fields.album = ID3TagCodec.firstText(frames, id: "TALB")
            fields.lyrics = ID3TagCodec.firstLyrics(frames)
            fields.genre = ID3TagCodec.firstText(frames, id: "TCON")
            let yearText = ID3TagCodec.firstText(frames, id: "TDRC")
                ?? ID3TagCodec.firstText(frames, id: "TYER")
            if let yearText { fields.year = GenreVocabulary.year(in: yearText) }
            fields.cover = ID3TagCodec.cover(frames)
        }
        fields.duration = MPEGFrame.duration(data, in: body)
        return fields
    }

    static func rewrite(_ data: Data, fields: TagFieldSet) -> TagContainerEditOutcome {
        guard fields.hasWritableTags else { return .rewritten(data) }
        guard let bodyRange = audioBodyRange(data) else {
            return .failed("MP3 标签头损坏")
        }
        let oldTag = ID3TagCodec.parse(data)
        var frameData: [Data] = []
        if let oldTag {
            for frame in ID3TagCodec.preservedFrames(from: oldTag, fields: fields) {
                let status = ID3TagCodec.v23StatusFlags(frame, sourceVersion: oldTag.version)
                guard let rebuilt = ID3TagCodec.v23Frame(id: frame.id, statusFlags: status,
                                                         payload: frame.payload) else {
                    return .failed("ID3 旧帧重建失败")
                }
                frameData.append(rebuilt)
            }
        }
        guard let textFrames = managedFrames(fields) else {
            return .failed("标签字段编码失败")
        }
        frameData.append(contentsOf: textFrames)
        guard let tag = ID3TagCodec.v23Tag(frames: frameData) else {
            return .failed("ID3 标签过大")
        }
        guard let audio = TagBytes.slice(data, bodyRange) else {
            return .failed("音频体读取失败")
        }
        var output = tag
        output.append(audio)
        if hasID3v1(data) {
            guard let tail = TagBytes.slice(data, (data.count - id3v1Length)..<data.count) else {
                return .failed("ID3v1 尾巴读取失败")
            }
            output.append(tail)
        }
        return .rewritten(output)
    }

    private static func managedFrames(_ fields: TagFieldSet) -> [Data]? {
        var frames: [Data] = []
        let texts: [(String, String?)] = [
            ("TIT2", TagBytes.nullFree(fields.title)),
            ("TPE1", TagBytes.nullFree(fields.artist)),
            ("TALB", TagBytes.nullFree(fields.album))
        ]
        for (id, value) in texts {
            guard let value else { continue }
            guard let frame = ID3TagCodec.textFrame(id: id, text: value) else { return nil }
            frames.append(frame)
        }
        if let lyrics = TagBytes.nullFree(fields.lyrics) {
            guard let frame = ID3TagCodec.lyricsFrame(lyrics) else { return nil }
            frames.append(frame)
        }
        if let cover = fields.coverData, !cover.isEmpty {
            guard let frame = ID3TagCodec.coverFrame(cover) else { return nil }
            frames.append(frame)
        }
        return frames
    }

    private static func hasID3v1(_ data: Data) -> Bool {
        guard data.count >= id3v1Length else { return false }
        return TagBytes.matches(data, at: data.count - id3v1Length, ascii: "TAG")
    }
}

import Foundation


























enum DownloadCompanion {



    struct Sidecars: Equatable {
        var lyricsURL: URL?
        var coverURL: URL?
        var embedded: Bool
    }










    static func baseName(for audio: URL) -> String {
        audio.deletingPathExtension().lastPathComponent
    }


    static func lyricsURL(in directory: URL, baseName: String) -> URL {
        directory.appendingPathComponent(baseName).appendingPathExtension("lrc")
    }




    static func coverURL(in directory: URL, baseName: String) -> URL {
        directory.appendingPathComponent(baseName).appendingPathExtension("jpg")
    }



    static func legacyLyricsURL(for audio: URL) -> URL {
        audio.deletingPathExtension().appendingPathExtension("lrc")
    }

    static func legacyCoverURL(for audio: URL) -> URL {
        audio.deletingPathExtension().appendingPathExtension("jpg")
    }














    static func writeSidecars(audio: URL,
                              lyricsText: String?,
                              coverData: Data?,
                              lyricsDirectory: URL,
                              coverDirectory: URL) -> Sidecars {
        var result = Sidecars(lyricsURL: nil, coverURL: nil, embedded: false)
        let base = baseName(for: audio)

        if let lyricsText, !lyricsText.isEmpty {
            let url = lyricsURL(in: lyricsDirectory, baseName: base)

            if let data = lyricsText.data(using: .utf8),
               (try? data.write(to: url, options: .atomic)) != nil {
                result.lyricsURL = url
            }
        }

        if let coverData, !coverData.isEmpty {
            let url = coverURL(in: coverDirectory, baseName: base)
            if (try? coverData.write(to: url, options: .atomic)) != nil {
                result.coverURL = url
            }
        }

        return result
    }





    static func readLyrics(from audio: URL, in directories: [URL]) -> [LyricLine]? {
        let base = baseName(for: audio)
        var candidates = directories.map { lyricsURL(in: $0, baseName: base) }
        candidates.append(legacyLyricsURL(for: audio))
        for url in candidates {
            guard let data = try? Data(contentsOf: url), !data.isEmpty,
                  let text = String(data: data, encoding: .utf8) else { continue }
            if let lines = parseLRC(text) { return lines }
        }
        return nil
    }


    static func readCover(from audio: URL, in directories: [URL]) -> Data? {
        let base = baseName(for: audio)
        var candidates = directories.map { coverURL(in: $0, baseName: base) }
        candidates.append(legacyCoverURL(for: audio))
        for url in candidates {
            if let data = try? Data(contentsOf: url), !data.isEmpty { return data }
        }
        return nil
    }


    private static func parseLRC(_ text: String) -> [LyricLine]? {
        var text = text

        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }

        var lines: [LyricLine] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            if line.hasSuffix("\r") { line.removeLast() }


            var cursor = line.startIndex
            var times: [Int] = []
            while cursor < line.endIndex, line[cursor] == "[" {
                guard let close = line[cursor...].firstIndex(of: "]") else { break }
                let tag = String(line[line.index(after: cursor)..<close])


                guard let ms = parseTimeTag(tag) else { break }
                times.append(ms)
                cursor = line.index(after: close)
            }
            guard !times.isEmpty else { continue }

            let body = String(line[cursor...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            for ms in times {
                lines.append(LyricLine(timeMs: max(0, ms), text: body))
            }
        }

        guard !lines.isEmpty else { return nil }
        return lines.sorted { $0.timeMs < $1.timeMs }
    }








    static func removeSidecars(audio: URL, lyricsDirectory: URL, coverDirectory: URL) {
        let fm = FileManager.default
        let base = baseName(for: audio)
        try? fm.removeItem(at: lyricsURL(in: lyricsDirectory, baseName: base))
        try? fm.removeItem(at: coverURL(in: coverDirectory, baseName: base))
        try? fm.removeItem(at: legacyLyricsURL(for: audio))
        try? fm.removeItem(at: legacyCoverURL(for: audio))
    }















    static func lrcText(from lines: [LyricLine], title: String, artist: String, durationSec: Int) -> String {
        var out = ""
        out += "[ti:\(metadataValue(title))]\n"
        out += "[ar:\(metadataValue(artist))]\n"
        out += "[al:]\n"
        let total = max(0, durationSec)
        out += "[length:\(pad2(total / 60)):\(pad2(total % 60))]\n"


        let ordered = lines.enumerated().sorted { lhs, rhs in
            if lhs.element.timeMs == rhs.element.timeMs { return lhs.offset < rhs.offset }
            return lhs.element.timeMs < rhs.element.timeMs
        }
        for pair in ordered {
            let text = lineText(pair.element.text)
            guard !text.isEmpty else { continue }
            let ms = max(0, pair.element.timeMs)
            let minutes = ms / 60_000
            let seconds = (ms / 1_000) % 60

            let centis = (ms % 1_000) / 10
            out += "[\(pad2(minutes)):\(pad2(seconds)).\(pad2(centis))]\(text)\n"
        }
        return out
    }































    static func id3Tag(title: String, artist: String, album: String,
                       coverData: Data?, coverMime: String, lyrics: String) -> Data {
        var frames = Data()

        addTextFrame("TIT2", title, to: &frames)
        addTextFrame("TPE1", artist, to: &frames)
        addTextFrame("TALB", album, to: &frames)

        if let coverData, !coverData.isEmpty {
            var payload = Data([0x03])
            payload.append(contentsOf: Array(normalizedMime(coverMime).utf8))
            payload.append(0x00)
            payload.append(0x03)
            payload.append(0x00)
            payload.append(coverData)
            frames.append(frame("APIC", payload))
        }

        let lyricsText = frameText(lyrics)
        if !lyricsText.isEmpty {
            var payload = Data([0x03])
            payload.append(contentsOf: Array("zho".utf8))
            payload.append(0x00)
            payload.append(contentsOf: Array(lyricsText.utf8))
            frames.append(frame("USLT", payload))
        }

        var tag = Data()
        tag.append(contentsOf: Array("ID3".utf8))
        tag.append(contentsOf: [0x04, 0x00, 0x00])
        tag.append(contentsOf: syncsafe(frames.count))
        tag.append(frames)
        return tag
    }







    static func canEmbed(extension ext: String) -> Bool {
        var e = ext.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if e.hasPrefix(".") { e.removeFirst() }
        switch e {
        case "m4a", "mp4", "mp3", "flac":
            return true
        default:
            return false
        }
    }




















    enum ID3Tags {



        struct Fields: Equatable {
            var title = ""
            var artist = ""
            var album = ""

            var durationMs = 0

            var cover: Data?
            var coverMime = "image/jpeg"

            var lyrics: String?

            var isEmpty: Bool {
                ID3Tags.trim(title).isEmpty && ID3Tags.trim(artist).isEmpty
                    && ID3Tags.trim(album).isEmpty && durationMs <= 0
                    && (cover?.isEmpty ?? true) && ID3Tags.trim(lyrics ?? "").isEmpty
            }
        }


        static func image(inFileData data: Data) -> Data? {
            reading(inFileData: data).cover
        }


        static func hasImage(inFileData data: Data) -> Bool {
            image(inFileData: data) != nil
        }



        static func reading(inFileData data: Data) -> Fields {
            var out = Fields()
            guard let tag = tagInfo(data) else { return out }
            let bytes = [UInt8](data)
            guard let list = frames(bytes, tag: tag) else { return out }
            var coverFallback: Data?
            for frame in list {
                switch frame.id {
                case "TIT2":
                    if out.title.isEmpty, let s = parseText(bytes, body: frame.body) { out.title = s }
                case "TPE1":
                    if out.artist.isEmpty, let s = parseText(bytes, body: frame.body) { out.artist = s }
                case "TALB":
                    if out.album.isEmpty, let s = parseText(bytes, body: frame.body) { out.album = s }
                case "TLEN":
                    if out.durationMs == 0, let s = parseText(bytes, body: frame.body),
                       let ms = Int(s.trimmingCharacters(in: .whitespaces)) { out.durationMs = ms }
                case "USLT":
                    if out.lyrics == nil, let s = parseUSLT(bytes, body: frame.body) { out.lyrics = s }
                case "APIC":
                    guard let parsed = parseAPIC(bytes, body: frame.body) else { continue }
                    if parsed.type == 3 {
                        out.cover = Data(bytes[parsed.image])
                    } else if coverFallback == nil {
                        coverFallback = Data(bytes[parsed.image])
                    }
                default:
                    break
                }
            }
            if out.cover == nil { out.cover = coverFallback }
            return out
        }


        static func matches(_ want: Fields, inFileData data: Data) -> Bool {
            satisfied(want, by: reading(inFileData: data))
        }



        static func satisfied(_ want: Fields, by have: Fields) -> Bool {
            func ok(_ w: String, _ h: String) -> Bool {
                let a = trim(w)
                return a.isEmpty || trim(h) == a
            }
            if !ok(want.title, have.title) { return false }
            if !ok(want.artist, have.artist) { return false }
            if !ok(want.album, have.album) { return false }
            if want.durationMs > 0, abs(have.durationMs - want.durationMs) > 1_500 { return false }
            if let cover = want.cover, !cover.isEmpty, have.cover != cover { return false }
            if !trim(want.lyrics ?? "").isEmpty,
               trim(have.lyrics ?? "") != trim(want.lyrics ?? "") { return false }
            return true
        }



        static func tagLength(headBytes head: [UInt8]) -> Int? {
            guard head.count >= 10 else { return 0 }
            guard head[0] == 0x49, head[1] == 0x44, head[2] == 0x33 else { return 0 }
            let version = head[3]
            let flags = head[5]
            guard version == 3 || version == 4 else { return nil }
            guard flags & 0x80 == 0, flags & 0x40 == 0 else { return nil }
            if version >= 4, flags & 0x10 != 0 { return nil }
            let size = syncsafeValue(head, at: 6)
            guard size >= 0 else { return nil }
            return 10 + size
        }



        static func rewriting(tagBytes: Data, fields want: Fields) -> Data? {
            guard !want.isEmpty else { return nil }
            let replace = replacedIDs(want)
            let bytes = [UInt8](tagBytes)

            guard let tag = tagInfo(tagBytes) else {
                guard !startsWithID3(tagBytes) else { return nil }
                let frames = newFrames(want, version: 4)
                guard !frames.isEmpty else { return nil }
                var out = tagHeader(version: 4, framesLength: frames.count)
                out.append(frames)
                return out
            }

            guard let list = frames(bytes, tag: tag) else { return nil }
            var kept = Data()
            for frame in list where !replace.contains(frame.id) {
                kept.append(tagBytes.subdata(in: frame.start..<frame.end))
            }
            kept.append(newFrames(want, version: tag.version))
            guard !kept.isEmpty else { return nil }

            var out = tagHeader(version: tag.version, framesLength: kept.count)
            out.append(kept)
            return out
        }


        static func rewriting(inFileData data: Data, fields want: Fields) -> Data? {
            guard !want.isEmpty else { return nil }
            let head = [UInt8](data.prefix(10))
            guard let oldLength = tagLength(headBytes: head) else { return nil }
            guard oldLength <= data.count else { return nil }
            let oldTag = data.subdata(in: 0..<oldLength)
            guard let newTag = rewriting(tagBytes: oldTag, fields: want) else { return nil }
            var out = newTag
            out.append(data.subdata(in: oldLength..<data.count))
            return out
        }



        private struct Tag {
            var version: UInt8
            var framesStart: Int
            var end: Int
        }

        private struct Frame {
            var id: String
            var start: Int
            var end: Int
            var body: Range<Int> { (start + 10)..<end }
        }

        static func startsWithID3(_ data: Data) -> Bool {
            guard data.count >= 3 else { return false }
            let head = [UInt8](data.prefix(3))
            return head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33
        }



        private static func tagInfo(_ data: Data) -> Tag? {
            guard startsWithID3(data), data.count >= 10 else { return nil }
            let head = [UInt8](data.prefix(10))
            let version = head[3]
            guard version == 3 || version == 4 else { return nil }
            let flags = head[5]
            guard flags & 0x80 == 0, flags & 0x40 == 0 else { return nil }
            if version >= 4, flags & 0x10 != 0 { return nil }
            let size = syncsafeValue(head, at: 6)
            guard size >= 0, 10 + size <= data.count else { return nil }
            return Tag(version: version, framesStart: 10, end: 10 + size)
        }


        private static func frames(_ bytes: [UInt8], tag: Tag) -> [Frame]? {
            var out: [Frame] = []
            var i = tag.framesStart
            while i + 10 <= tag.end {
                guard let id = frameID(bytes, at: i) else { break }
                guard let size = frameSize(bytes, at: i, version: tag.version), size >= 0 else { return nil }
                let end = i + 10 + size
                guard end <= tag.end else { return nil }
                out.append(Frame(id: id, start: i, end: end))
                i = end
            }
            return out
        }


        private static func frameID(_ bytes: [UInt8], at index: Int) -> String? {
            guard index + 4 <= bytes.count else { return nil }
            var chars: [UInt8] = []
            for k in 0..<4 {
                let b = bytes[index + k]
                guard (b >= 0x41 && b <= 0x5A) || (b >= 0x30 && b <= 0x39) else { return nil }
                chars.append(b)
            }
            return String(decoding: chars, as: UTF8.self)
        }

        private static func frameSize(_ bytes: [UInt8], at index: Int, version: UInt8) -> Int? {
            guard index + 10 <= bytes.count else { return nil }
            if version >= 4 { return syncsafeValue(bytes, at: index + 4) }
            let v = (Int(bytes[index + 4]) << 24) | (Int(bytes[index + 5]) << 16)
                | (Int(bytes[index + 6]) << 8) | Int(bytes[index + 7])
            return v >= 0 ? v : nil
        }

        private static func syncsafeValue(_ bytes: [UInt8], at index: Int) -> Int {
            guard index + 3 < bytes.count else { return -1 }
            return (Int(bytes[index] & 0x7F) << 21)
                | (Int(bytes[index + 1] & 0x7F) << 14)
                | (Int(bytes[index + 2] & 0x7F) << 7)
                | Int(bytes[index + 3] & 0x7F)
        }




        private static func parseText(_ bytes: [UInt8], body: Range<Int>) -> String? {
            guard body.lowerBound < body.upperBound else { return nil }
            let encoding = bytes[body.lowerBound]
            return decode(bytes, encoding: encoding,
                          from: body.lowerBound + 1, to: body.upperBound)
        }


        private static func parseUSLT(_ bytes: [UInt8], body: Range<Int>) -> String? {
            var i = body.lowerBound
            guard i + 4 <= body.upperBound else { return nil }
            let encoding = bytes[i]
            i += 4
            if encoding == 1 || encoding == 2 {

                while i + 1 < body.upperBound {
                    if bytes[i] == 0x00, bytes[i + 1] == 0x00 { i += 2; break }
                    i += 2
                }
            } else {
                while i < body.upperBound, bytes[i] != 0x00 { i += 1 }
                guard i < body.upperBound else { return nil }
                i += 1
            }
            guard i < body.upperBound else { return nil }
            return decode(bytes, encoding: encoding, from: i, to: body.upperBound)
        }


        private static func decode(_ bytes: [UInt8], encoding: UInt8,
                                   from start: Int, to end: Int) -> String? {
            guard start < end else { return nil }
            var content = Array(bytes[start..<end])
            switch encoding {
            case 0:
                while let last = content.last, last == 0x00 { content.removeLast() }
                return String(bytes: content, encoding: .isoLatin1)
            case 1, 2:
                while content.count >= 2,
                      content[content.count - 1] == 0x00, content[content.count - 2] == 0x00 {
                    content.removeLast(2)
                }
                if content.count >= 2, content[0] == 0xFF, content[1] == 0xFE {
                    return String(bytes: content.dropFirst(2), encoding: .utf16LittleEndian)
                }
                if content.count >= 2, content[0] == 0xFE, content[1] == 0xFF {
                    return String(bytes: content.dropFirst(2), encoding: .utf16BigEndian)
                }
                return String(bytes: content, encoding: .utf16LittleEndian)
            case 3:
                while let last = content.last, last == 0x00 { content.removeLast() }
                return String(bytes: content, encoding: .utf8)
            default:
                return nil
            }
        }



        private static func parseAPIC(_ bytes: [UInt8], body: Range<Int>)
            -> (type: UInt8, image: Range<Int>)? {
            var i = body.lowerBound
            guard i < body.upperBound else { return nil }
            let encoding = bytes[i]
            i += 1
            while i < body.upperBound, bytes[i] != 0x00 { i += 1 }
            guard i < body.upperBound else { return nil }
            i += 1
            guard i < body.upperBound else { return nil }
            let pictureType = bytes[i]
            i += 1
            if encoding == 1 || encoding == 2 {

                while i + 1 < body.upperBound {
                    if bytes[i] == 0x00, bytes[i + 1] == 0x00 { i += 2; break }
                    i += 2
                }
            } else {
                while i < body.upperBound, bytes[i] != 0x00 { i += 1 }
                guard i < body.upperBound else { return nil }
                i += 1
            }
            guard i < body.upperBound else { return nil }
            return (pictureType, i..<body.upperBound)
        }




        private static func replacedIDs(_ want: Fields) -> Set<String> {
            var ids: Set<String> = []
            if !trim(want.title).isEmpty { ids.insert("TIT2") }
            if !trim(want.artist).isEmpty { ids.insert("TPE1") }
            if !trim(want.album).isEmpty { ids.insert("TALB") }
            if want.durationMs > 0 { ids.insert("TLEN") }
            if let cover = want.cover, !cover.isEmpty {
                ids.insert("APIC")
                ids.insert("PIC")
            }
            if !trim(want.lyrics ?? "").isEmpty { ids.insert("USLT") }
            return ids
        }

        private static func newFrames(_ want: Fields, version: UInt8) -> Data {
            var out = Data()
            let texts: [(String, String)] = [("TIT2", want.title),
                                             ("TPE1", want.artist),
                                             ("TALB", want.album)]
            for (id, raw) in texts where !trim(raw).isEmpty {
                out.append(frameWith(id, textPayload(trim(raw), version: version), version: version))
            }
            if want.durationMs > 0 {
                out.append(frameWith("TLEN", textPayload(String(want.durationMs), version: version),
                                     version: version))
            }
            if let cover = want.cover, !cover.isEmpty {
                out.append(apicFrame(cover: cover, mime: want.coverMime, version: version))
            }
            if let lyrics = want.lyrics, !trim(lyrics).isEmpty {
                out.append(usltFrame(lyrics, version: version))
            }
            return out
        }


        private static func textPayload(_ text: String, version: UInt8) -> Data {
            if version >= 4 {
                var payload = Data([0x03])
                payload.append(contentsOf: Array(text.utf8))
                return payload
            }
            if text.unicodeScalars.allSatisfy({ $0.value < 0x80 }) {
                var payload = Data([0x00])
                payload.append(contentsOf: Array(text.utf8))
                return payload
            }
            return utf16Payload(text)
        }


        private static func utf16Payload(_ text: String) -> Data {
            var payload = Data([0x01, 0xFF, 0xFE])
            for unit in text.utf16 {
                payload.append(UInt8(truncatingIfNeeded: unit))
                payload.append(UInt8(truncatingIfNeeded: unit >> 8))
            }
            return payload
        }


        private static func usltFrame(_ lyrics: String, version: UInt8) -> Data {
            var payload: Data
            if version >= 4 {
                payload = Data([0x03])
            } else if lyrics.unicodeScalars.allSatisfy({ $0.value < 0x80 }) {
                payload = Data([0x00])
            } else {
                payload = Data([0x01])
            }
            payload.append(contentsOf: Array("zho".utf8))
            if payload[0] == 0x01 {

                payload.append(contentsOf: [0x00, 0x00, 0xFF, 0xFE])
                for unit in lyrics.utf16 {
                    payload.append(UInt8(truncatingIfNeeded: unit))
                    payload.append(UInt8(truncatingIfNeeded: unit >> 8))
                }
            } else {
                payload.append(0x00)
                payload.append(contentsOf: Array(lyrics.utf8))
            }
            return frameWith("USLT", payload, version: version)
        }

        private static func apicFrame(cover: Data, mime: String, version: UInt8) -> Data {


            var payload = Data([version >= 4 ? 0x03 : 0x00])
            payload.append(contentsOf: Array(normalizedMime(mime).utf8))
            payload.append(0x00)
            payload.append(0x03)
            payload.append(0x00)
            payload.append(cover)
            return frameWith("APIC", payload, version: version)
        }

        private static func frameWith(_ id: String, _ payload: Data, version: UInt8) -> Data {
            var data = Data()
            let idBytes = Array(id.utf8)
            guard idBytes.count == 4 else { return data }
            data.append(contentsOf: idBytes)
            if version >= 4 {
                data.append(contentsOf: syncsafe(payload.count))
            } else {
                let size = max(0, min(payload.count, Int(Int32.max)))
                data.append(contentsOf: [UInt8((size >> 24) & 0xFF), UInt8((size >> 16) & 0xFF),
                                         UInt8((size >> 8) & 0xFF), UInt8(size & 0xFF)])
            }
            data.append(contentsOf: [0x00, 0x00])
            data.append(payload)
            return data
        }

        private static func tagHeader(version: UInt8, framesLength: Int) -> Data {
            var head = Data()
            head.append(contentsOf: Array("ID3".utf8))
            head.append(contentsOf: [version, 0x00, 0x00])
            head.append(contentsOf: syncsafe(framesLength))
            return head
        }


        static func trim(_ raw: String) -> String {
            raw.replacingOccurrences(of: "\u{0000}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

















    enum FlacTags {


        static func hasImage(inFileData data: Data) -> Bool {
            reading(inFileData: data).cover != nil
        }


        static func reading(inFileData data: Data) -> ID3Tags.Fields {
            var out = ID3Tags.Fields()
            let bytes = [UInt8](data)
            guard let layout = layout(bytes) else { return out }

            for block in layout.blocks where block.type == 4 {
                guard let pairs = comments(in: bytes, block: block) else { continue }
                for pair in pairs {
                    switch pair.key.uppercased() {
                    case "TITLE":
                        if out.title.isEmpty { out.title = pair.value }
                    case "ARTIST":
                        if out.artist.isEmpty { out.artist = pair.value }
                    case "ALBUM":
                        if out.album.isEmpty { out.album = pair.value }
                    case "UNSYNCEDLYRICS", "LYRICS":
                        if out.lyrics == nil { out.lyrics = pair.value }
                    default:
                        break
                    }
                }
            }

            var fallback: Data?
            for block in layout.blocks where block.type == 6 {
                guard let pic = picture(in: bytes, block: block) else { continue }
                if pic.type == 3 { out.cover = pic.image; break }
                if fallback == nil { fallback = pic.image }
            }
            if out.cover == nil { out.cover = fallback }
            return out
        }


        static func matches(_ want: ID3Tags.Fields, inFileData data: Data) -> Bool {
            let have = reading(inFileData: data)
            if !ID3Tags.trim(want.title).isEmpty,
               ID3Tags.trim(have.title) != ID3Tags.trim(want.title) { return false }
            if !ID3Tags.trim(want.artist).isEmpty,
               ID3Tags.trim(have.artist) != ID3Tags.trim(want.artist) { return false }
            if !ID3Tags.trim(want.album).isEmpty,
               ID3Tags.trim(have.album) != ID3Tags.trim(want.album) { return false }
            if let cover = want.cover, !cover.isEmpty, have.cover != cover { return false }
            if !ID3Tags.trim(want.lyrics ?? "").isEmpty,
               ID3Tags.trim(have.lyrics ?? "") != ID3Tags.trim(want.lyrics ?? "") { return false }
            return true
        }


        static func rewriting(inFileData data: Data, fields want: ID3Tags.Fields) -> Data? {
            guard let rewritten = rewritingMetadata(prefix: data, fields: want) else { return nil }
            var out = rewritten.metadata
            out.append(data.subdata(in: rewritten.audioStart..<data.count))
            return out
        }




        static func rewritingMetadata(prefix: Data, fields want: ID3Tags.Fields)
            -> (metadata: Data, audioStart: Int)? {
            guard !want.isEmpty else { return nil }
            let bytes = [UInt8](prefix)
            guard let layout = layout(bytes),
                  let first = layout.blocks.first, first.type == 0,
                  layout.audioStart <= prefix.count else { return nil }

            var kept: [(type: Int, payload: Data)] = []
            var existingPairs: [Comment] = []
            var vendor: String?

            for block in layout.blocks {
                switch block.type {
                case 0:
                    kept.append((0, Data(bytes[(block.start + 4)..<block.end])))
                case 1:
                    continue
                case 4:
                    if existingPairs.isEmpty { existingPairs = comments(in: bytes, block: block) ?? [] }
                    if vendor == nil { vendor = vendorString(in: bytes, block: block) }
                    continue
                case 6:
                    if pictureType(in: bytes, block: block) == 3 { continue }
                    kept.append((6, Data(bytes[(block.start + 4)..<block.end])))
                default:
                    kept.append((block.type, Data(bytes[(block.start + 4)..<block.end])))
                }
            }

            let managed = ["TITLE", "ARTIST", "ALBUM", "UNSYNCEDLYRICS", "LYRICS"]
            var pairs = existingPairs.filter { !managed.contains($0.key.uppercased()) }
            if !ID3Tags.trim(want.title).isEmpty {
                pairs.append(Comment(key: "TITLE", value: ID3Tags.trim(want.title)))
            }
            if !ID3Tags.trim(want.artist).isEmpty {
                pairs.append(Comment(key: "ARTIST", value: ID3Tags.trim(want.artist)))
            }
            if !ID3Tags.trim(want.album).isEmpty {
                pairs.append(Comment(key: "ALBUM", value: ID3Tags.trim(want.album)))
            }
            if let lyrics = want.lyrics, !ID3Tags.trim(lyrics).isEmpty {
                pairs.append(Comment(key: "UNSYNCEDLYRICS", value: lyrics))
            }
            kept.append((4, vorbisComment(vendor: vendor ?? "JZ Music", pairs: pairs)))

            if let cover = want.cover, !cover.isEmpty {
                kept.append((6, pictureBlock(cover: cover, mime: want.coverMime)))
            }
            guard !kept.isEmpty else { return nil }

            var out = Data()
            out.append(contentsOf: Array("fLaC".utf8))
            for (index, block) in kept.enumerated() {
                let isLast = index == kept.count - 1
                let payload = block.payload

                guard payload.count < 0x100_0000 else { return nil }
                out.append(UInt8((isLast ? 0x80 : 0x00) | UInt8(block.type & 0x7F)))
                out.append(UInt8((payload.count >> 16) & 0xFF))
                out.append(UInt8((payload.count >> 8) & 0xFF))
                out.append(UInt8(payload.count & 0xFF))
                out.append(payload)
            }
            return (out, layout.audioStart)
        }


        static func imageSize(_ data: Data) -> (width: Int, height: Int)? {
            let b = [UInt8](data)

            if b.count > 24, b[0] == 0x89, b[1] == 0x50, b[2] == 0x4E, b[3] == 0x47 {
                let w = int32BE(b, at: 16), h = int32BE(b, at: 20)
                return (w > 0 && h > 0) ? (w, h) : nil
            }

            guard b.count > 9, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
            var i = 2
            while i + 9 < b.count {
                guard b[i] == 0xFF else { i += 1; continue }
                let marker = b[i + 1]
                if marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7) {
                    i += 2
                    continue
                }
                guard i + 4 <= b.count else { return nil }
                let len = (Int(b[i + 2]) << 8) | Int(b[i + 3])
                guard len >= 2, i + 2 + len <= b.count else { return nil }
                let isSOF = (marker >= 0xC0 && marker <= 0xCF)
                    && marker != 0xC4 && marker != 0xC8 && marker != 0xCC
                if isSOF {
                    let h = (Int(b[i + 5]) << 8) | Int(b[i + 6])
                    let w = (Int(b[i + 7]) << 8) | Int(b[i + 8])
                    return (w > 0 && h > 0) ? (w, h) : nil
                }
                i += 2 + len
            }
            return nil
        }



        private struct Block {
            var type: Int
            var start: Int
            var end: Int
        }

        private struct Layout {
            var magic: Int
            var audioStart: Int
            var blocks: [Block]
        }

        private struct Comment {
            var key: String
            var value: String
        }

        private struct Picture {
            var type: Int
            var image: Data
        }


        private static func layout(_ bytes: [UInt8]) -> Layout? {
            var magic = 0
            if bytes.count >= 10, bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 {
                let version = bytes[3]
                var size = 0
                if version < 3 {
                    size = (Int(bytes[6] & 0x7F) << 14) | (Int(bytes[7] & 0x7F) << 7)
                        | Int(bytes[8] & 0x7F)
                } else {
                    size = (Int(bytes[6] & 0x7F) << 21) | (Int(bytes[7] & 0x7F) << 14)
                        | (Int(bytes[8] & 0x7F) << 7) | Int(bytes[9] & 0x7F)
                }
                var total = 10 + size
                if version >= 4, bytes[5] & 0x10 != 0 { total += 10 }
                guard total >= 10, total < bytes.count else { return nil }
                magic = total
            }
            guard magic + 4 <= bytes.count,
                  bytes[magic] == 0x66, bytes[magic + 1] == 0x4C,
                  bytes[magic + 2] == 0x61, bytes[magic + 3] == 0x43 else { return nil }

            var blocks: [Block] = []
            var i = magic + 4
            var last = false
            var guardCount = 0
            while !last {
                guardCount += 1
                guard guardCount <= 64, i + 4 <= bytes.count else { return nil }
                let head = bytes[i]
                last = (head & 0x80) != 0
                let type = Int(head & 0x7F)
                let len = (Int(bytes[i + 1]) << 16) | (Int(bytes[i + 2]) << 8) | Int(bytes[i + 3])
                let end = i + 4 + len
                guard end <= bytes.count else { return nil }
                blocks.append(Block(type: type, start: i, end: end))
                i = end
            }
            return Layout(magic: magic, audioStart: i, blocks: blocks)
        }

        private static func vendorString(in bytes: [UInt8], block: Block) -> String? {
            var i = block.start + 4
            guard i + 4 <= block.end else { return nil }
            let len = int32LE(bytes, at: i)
            guard len >= 0, i + 4 + len <= block.end else { return nil }
            i += 4
            return String(decoding: bytes[i..<(i + len)], as: UTF8.self)
        }

        private static func comments(in bytes: [UInt8], block: Block) -> [Comment]? {
            var i = block.start + 4
            let end = block.end
            guard i + 4 <= end else { return nil }
            let vendorLen = int32LE(bytes, at: i)
            guard vendorLen >= 0, i + 4 + vendorLen + 4 <= end else { return nil }
            i += 4 + vendorLen
            let count = int32LE(bytes, at: i)
            guard count >= 0, count <= 20_000 else { return nil }
            i += 4
            var out: [Comment] = []
            for _ in 0..<count {
                guard i + 4 <= end else { return nil }
                let len = int32LE(bytes, at: i)
                guard len >= 0, i + 4 + len <= end else { return nil }
                let raw = String(decoding: bytes[(i + 4)..<(i + 4 + len)], as: UTF8.self)
                if let eq = raw.firstIndex(of: "=") {
                    out.append(Comment(key: String(raw[..<eq]),
                                       value: String(raw[raw.index(after: eq)...])))
                }
                i += 4 + len
            }
            return out
        }

        private static func pictureType(in bytes: [UInt8], block: Block) -> Int? {
            guard block.start + 8 <= block.end else { return nil }
            return int32BE(bytes, at: block.start + 4)
        }

        private static func picture(in bytes: [UInt8], block: Block) -> Picture? {
            var i = block.start + 4
            let end = block.end
            guard i + 4 <= end else { return nil }
            let type = int32BE(bytes, at: i)
            i += 4
            guard i + 4 <= end else { return nil }
            let mimeLen = int32BE(bytes, at: i)
            i += 4
            guard mimeLen >= 0, i + mimeLen <= end else { return nil }
            i += mimeLen
            guard i + 4 <= end else { return nil }
            let descLen = int32BE(bytes, at: i)
            i += 4
            guard descLen >= 0, i + descLen <= end else { return nil }
            i += descLen
            i += 16
            guard i + 4 <= end else { return nil }
            let dataLen = int32BE(bytes, at: i)
            i += 4
            guard dataLen >= 0, i + dataLen <= end else { return nil }
            return Picture(type: type, image: Data(bytes[i..<(i + dataLen)]))
        }



        private static func vorbisComment(vendor: String, pairs: [Comment]) -> Data {
            var out = Data()
            let vendorBytes = Array(vendor.utf8)
            appendLE32(&out, vendorBytes.count)
            out.append(contentsOf: vendorBytes)
            appendLE32(&out, pairs.count)
            for pair in pairs {
                let text = Array("\(pair.key)=\(pair.value)".utf8)
                appendLE32(&out, text.count)
                out.append(contentsOf: text)
            }
            return out
        }

        private static func pictureBlock(cover: Data, mime: String) -> Data {
            let mimeBytes = Array(normalizedMime(mime).utf8)
            let size = imageSize(cover) ?? (0, 0)
            var out = Data()
            appendBE32(&out, 3)
            appendBE32(&out, mimeBytes.count)
            out.append(contentsOf: mimeBytes)
            appendBE32(&out, 0)
            appendBE32(&out, size.width)
            appendBE32(&out, size.height)
            appendBE32(&out, 24)
            appendBE32(&out, 0)
            appendBE32(&out, cover.count)
            out.append(cover)
            return out
        }

        private static func appendLE32(_ data: inout Data, _ value: Int) {
            let v = max(0, min(value, 0x00FF_FFFF))
            data.append(UInt8(v & 0xFF))
            data.append(UInt8((v >> 8) & 0xFF))
            data.append(UInt8((v >> 16) & 0xFF))
            data.append(UInt8((v >> 24) & 0xFF))
        }

        private static func appendBE32(_ data: inout Data, _ value: Int) {
            let v = max(0, min(value, 0x7FFF_FFFF))
            data.append(UInt8((v >> 24) & 0xFF))
            data.append(UInt8((v >> 16) & 0xFF))
            data.append(UInt8((v >> 8) & 0xFF))
            data.append(UInt8(v & 0xFF))
        }

        private static func int32LE(_ bytes: [UInt8], at index: Int) -> Int {
            guard index + 3 < bytes.count else { return -1 }
            return Int(bytes[index]) | (Int(bytes[index + 1]) << 8)
                | (Int(bytes[index + 2]) << 16) | (Int(bytes[index + 3]) << 24)
        }

        private static func int32BE(_ bytes: [UInt8], at index: Int) -> Int {
            guard index + 3 < bytes.count else { return -1 }
            return (Int(bytes[index]) << 24) | (Int(bytes[index + 1]) << 16)
                | (Int(bytes[index + 2]) << 8) | Int(bytes[index + 3])
        }
    }







    enum FileTruth {









        static func truth(file: ID3Tags.Fields, song: Song,
                          coverSidecar: Data?, lyricsSidecar: String?) -> SongFileTruth {
            var out = SongFileTruth()
            out.hasCoverSidecar = !(coverSidecar?.isEmpty ?? true)
            out.hasLyricsSidecar = !ID3Tags.trim(lyricsSidecar ?? "").isEmpty

            func textTruth(_ want: String, _ have: String) -> FieldTruth {
                let w = ID3Tags.trim(want)
                let h = ID3Tags.trim(have)
                if w.isEmpty { return .empty }
                if h.isEmpty { return .missing }
                return h == w ? .ok : .differs
            }

            out.title = textTruth(song.name, file.title)
            out.artist = textTruth(song.singer, file.artist)
            out.album = textTruth(song.album, file.album)

            let fileCover = file.cover.flatMap { $0.isEmpty ? nil : $0 }
            switch (fileCover, coverSidecar) {
            case (nil, _):
                out.cover = .missing
            case (let f?, let s?) where !s.isEmpty:
                out.cover = (f == s) ? .ok : .differs
            case (_?, _):
                out.cover = .ok
            }

            let wantLyrics = ID3Tags.trim(lyricsSidecar ?? "")
            let haveLyrics = ID3Tags.trim(file.lyrics ?? "")
            if wantLyrics.isEmpty {
                out.lyrics = haveLyrics.isEmpty ? .empty : .ok
            } else if haveLyrics.isEmpty {
                out.lyrics = .missing
            } else {
                out.lyrics = haveLyrics == wantLyrics ? .ok : .differs
            }

            return out
        }


        static func unsupported(coverSidecar: Data?, lyricsSidecar: String?,
                                note: String? = nil) -> SongFileTruth {
            var out = SongFileTruth()
            out.unsupported = true
            out.note = note
            out.hasCoverSidecar = !(coverSidecar?.isEmpty ?? true)
            out.hasLyricsSidecar = !ID3Tags.trim(lyricsSidecar ?? "").isEmpty
            return out
        }


        static func label(_ state: SongFileState) -> String {
            switch state {
            case .inSync: return "文件已对齐"
            case .sidecarOnly: return "只在旁车"
            case .missing: return "没有封面"
            case .unsupported: return "容器不支持"
            case .fileMissing: return "文件已不在"
            }
        }
    }










    enum AudioContainer: String {
        case flac
        case mp3
        case m4a
        case ogg
        case wav
        case ape
        case unknown


        var canWriteTags: Bool {
            self == .flac || self == .mp3 || self == .m4a
        }

        var displayName: String {
            switch self {
            case .flac: return "FLAC"
            case .mp3: return "MP3"
            case .m4a: return "M4A"
            case .ogg: return "OGG"
            case .wav: return "WAV"
            case .ape: return "APE"
            case .unknown: return "认不出"
            }
        }
    }

    enum AudioSniff {



        static func container(prefix: [UInt8]) -> AudioContainer {
            if isID3(prefix) {
                let skip = id3Length(prefix) ?? 0
                if skip > 0, skip < prefix.count {
                    let inner = containerFrom(prefix, at: skip)
                    if inner != .unknown { return inner }
                }

                return .mp3
            }
            return containerFrom(prefix, at: 0)
        }

        private static func isID3(_ bytes: [UInt8]) -> Bool {
            bytes.count >= 3 && bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33
        }

        private static func id3Length(_ bytes: [UInt8]) -> Int? {
            guard bytes.count >= 10 else { return nil }
            let version = bytes[3]
            let flags = bytes[5]
            var size = 0
            if version < 3 {
                size = (Int(bytes[6] & 0x7F) << 14) | (Int(bytes[7] & 0x7F) << 7)
                    | Int(bytes[8] & 0x7F)
            } else {
                size = (Int(bytes[6] & 0x7F) << 21) | (Int(bytes[7] & 0x7F) << 14)
                    | (Int(bytes[8] & 0x7F) << 7) | Int(bytes[9] & 0x7F)
            }
            var total = 10 + size
            if version >= 4, flags & 0x10 != 0 { total += 10 }
            return total
        }

        private static func containerFrom(_ b: [UInt8], at i: Int) -> AudioContainer {
            func byte(_ offset: Int) -> UInt8? {
                let index = i + offset
                return index < b.count ? b[index] : nil
            }

            if byte(0) == 0x66, byte(1) == 0x4C, byte(2) == 0x61, byte(3) == 0x43 { return .flac }

            if byte(0) == 0x4F, byte(1) == 0x67, byte(2) == 0x67, byte(3) == 0x53 { return .ogg }

            if byte(0) == 0x52, byte(1) == 0x49, byte(2) == 0x46, byte(3) == 0x46,
               byte(8) == 0x57, byte(9) == 0x41, byte(10) == 0x56, byte(11) == 0x45 { return .wav }

            if byte(0) == 0x4D, byte(1) == 0x41, byte(2) == 0x43, byte(3) == 0x20 { return .ape }

            if byte(4) == 0x66, byte(5) == 0x74, byte(6) == 0x79, byte(7) == 0x70 { return .m4a }

            if let first = byte(0), first == 0xFF, let second = byte(1),
               (second & 0xE0) == 0xE0 { return .mp3 }
            return .unknown
        }
    }









    enum LocalTagRules {


        static func isSelfContained(fields: ID3Tags.Fields?) -> Bool {
            guard let fields else { return false }
            let title = ID3Tags.trim(fields.title)
            let artist = ID3Tags.trim(fields.artist)
            let hasCover = !(fields.cover?.isEmpty ?? true)
            return !title.isEmpty && !artist.isEmpty && hasCover
        }


        static func isFullySelfContained(fields: ID3Tags.Fields?) -> Bool {
            guard isSelfContained(fields: fields) else { return false }
            return !ID3Tags.trim(fields?.lyrics ?? "").isEmpty
        }
    }



    private static func addTextFrame(_ id: String, _ value: String, to frames: inout Data) {
        let text = frameText(value)
        guard !text.isEmpty else { return }
        var payload = Data([0x03])
        payload.append(contentsOf: Array(text.utf8))
        frames.append(frame(id, payload))
    }


    private static func frame(_ id: String, _ payload: Data) -> Data {
        var data = Data()
        let idBytes = Array(id.utf8)

        guard idBytes.count == 4 else { return data }
        data.append(contentsOf: idBytes)
        data.append(contentsOf: syncsafe(payload.count))
        data.append(contentsOf: [0x00, 0x00])
        data.append(payload)
        return data
    }



    private static func syncsafe(_ value: Int) -> [UInt8] {
        let v = max(0, min(value, 0x0FFF_FFFF))
        return [
            UInt8((v >> 21) & 0x7F),
            UInt8((v >> 14) & 0x7F),
            UInt8((v >> 7) & 0x7F),
            UInt8(v & 0x7F),
        ]
    }



    private static func frameText(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }


    private static func normalizedMime(_ raw: String) -> String {
        let mime = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !mime.isEmpty, mime.contains("/"),
              mime.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0x7F })
        else { return "image/jpeg" }
        return mime
    }





    private static func parseTimeTag(_ tag: String) -> Int? {
        let trimmed = tag.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
              let minutes = Int(parts[0]), minutes >= 0, minutes < 100_000 else { return nil }

        var secondsPart = String(parts[1])
        var fraction = ""
        if let dot = secondsPart.firstIndex(of: ".") {
            fraction = String(secondsPart[secondsPart.index(after: dot)...])
            secondsPart = String(secondsPart[..<dot])
        }
        guard let seconds = Int(secondsPart), seconds >= 0 else { return nil }



        var msText = fraction
        if msText.count > 3 { msText = String(msText.prefix(3)) }
        while msText.count < 3 { msText += "0" }
        let ms = Int(msText) ?? 0
        return minutes * 60_000 + seconds * 1_000 + ms
    }


    private static func metadataValue(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .trimmingCharacters(in: .whitespaces)
    }


    private static func lineText(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }


    private static func pad2(_ value: Int) -> String {
        let v = max(0, value)
        return v < 10 ? "0\(v)" : "\(v)"
    }
}









enum CompanionRetryRules {

    static let maxAttempts = 12

    static let backoff: [TimeInterval] = [2, 8, 30, 120, 600, 1800, 3600]


    static func backoffSeconds(attempt: Int) -> TimeInterval {
        backoff[min(max(attempt, 1) - 1, backoff.count - 1)]
    }


    static func shouldRetry(attempt: Int) -> Bool { attempt < maxAttempts }


    static let cooldownAfterGivingUp: TimeInterval = 3600
}

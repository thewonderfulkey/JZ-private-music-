import AVFoundation
import CoreMedia
import Foundation




















enum AudioTagEmbedder {











    static func embedM4A(fileURL: URL, title: String, artist: String, album: String,
                         coverData: Data?, lyrics: String) async -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return false }

        let metadata = makeMetadata(title: title, artist: artist, album: album,
                                    coverData: coverData, lyrics: lyrics)

        guard !metadata.isEmpty else { return false }



        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".embed-\(UUID().uuidString).m4a")
        defer { try? fm.removeItem(at: tempURL) }

        let asset = AVURLAsset(url: fileURL)
        guard let session = AVAssetExportSession(asset: asset,
                                                 presetName: AVAssetExportPresetPassthrough),
              session.supportedFileTypes.contains(.m4a) else { return false }
        session.outputURL = tempURL
        session.outputFileType = .m4a
        session.metadata = metadata
        session.shouldOptimizeForNetworkUse = false



        let finished = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            session.exportAsynchronously {
                continuation.resume(returning: session.status == .completed)
            }
        }
        guard finished else { return false }


        guard await isReadableAudioFile(tempURL) else { return false }

        do {
            _ = try fm.replaceItemAt(fileURL, withItemAt: tempURL)
            return true
        } catch {
            return false
        }
    }









    static func embedMP3(fileURL: URL, title: String, artist: String, album: String,
                         coverData: Data?, coverMime: String, lyrics: String) async -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return false }


        guard let original = try? Data(contentsOf: fileURL, options: .mappedIfSafe),
              !original.isEmpty else { return false }

        let body = stripID3v2(from: original)

        guard !body.isEmpty else { return false }

        let tag = DownloadCompanion.id3Tag(title: title, artist: artist, album: album,
                                           coverData: coverData, coverMime: coverMime,
                                           lyrics: lyrics)

        guard tag.count > 10 else { return false }

        var output = Data(capacity: tag.count + body.count)
        output.append(tag)
        output.append(body)

        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".embed-\(UUID().uuidString).mp3")
        defer { try? fm.removeItem(at: tempURL) }

        do {
            try output.write(to: tempURL, options: .atomic)
        } catch {
            return false
        }



        guard let size = (try? fm.attributesOfItem(atPath: tempURL.path))?[.size] as? Int64,
              size == Int64(output.count),
              let head = firstBytes(of: tempURL, count: 10), head.count == 10,
              head[0] == 0x49, head[1] == 0x44, head[2] == 0x33, head[3] == 0x04 else {
            return false
        }

        guard await isReadableAudioFile(tempURL) else { return false }

        do {
            _ = try fm.replaceItemAt(fileURL, withItemAt: tempURL)
            return true
        } catch {
            return false
        }
    }





    enum CoverEmbedOutcome: String, Sendable {
        case replaced
        case added
        case already
        case unsupported
        case failed
    }









    static func writeTags(fileURL: URL,
                          fields: DownloadCompanion.ID3Tags.Fields) async -> CoverEmbedOutcome {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path), !fields.isEmpty else { return .failed }

        switch container(of: fileURL) {
        case .mp3:
            return await writeMP3(fileURL: fileURL, fields: fields)
        case .flac:
            return await writeFLAC(fileURL: fileURL, fields: fields)
        case .m4a:
            return await writeM4A(fileURL: fileURL, fields: fields)
        case .ogg, .wav, .ape, .unknown:
            return .unsupported
        }
    }



    private static func writeMP3(fileURL: URL, fields: DownloadCompanion.ID3Tags.Fields)
        async -> CoverEmbedOutcome {
        guard let head = firstBytes(of: fileURL, count: 10),
              let tagLength = DownloadCompanion.ID3Tags.tagLength(headBytes: head) else { return .failed }
        var tagBytes: [UInt8] = []
        if tagLength > 0 {
            guard let bytes = firstBytes(of: fileURL, count: tagLength),
                  bytes.count == tagLength else { return .failed }
            tagBytes = bytes
        }

        let current = DownloadCompanion.ID3Tags.reading(inFileData: Data(tagBytes))
        if DownloadCompanion.ID3Tags.satisfied(fields, by: current) { return .already }
        let hadCover = !(current.cover?.isEmpty ?? true)

        guard let newTag = DownloadCompanion.ID3Tags.rewriting(tagBytes: Data(tagBytes),
                                                               fields: fields) else { return .failed }
        let newHead = [UInt8](newTag.prefix(4))
        guard newHead.count == 4, newHead[0] == 0x49, newHead[1] == 0x44, newHead[2] == 0x33,
              (newHead[3] == 0x03 || newHead[3] == 0x04) else { return .failed }

        guard await streamRewrite(fileURL: fileURL, header: newTag,
                                  copyFrom: tagLength, suffix: "mp3") else { return .failed }
        return hadCover ? .replaced : .added
    }



    private static func writeFLAC(fileURL: URL, fields: DownloadCompanion.ID3Tags.Fields)
        async -> CoverEmbedOutcome {
        guard let prefixBytes = firstBytes(of: fileURL, count: metadataProbeLimit) else { return .failed }
        let prefix = Data(prefixBytes)

        let current = DownloadCompanion.FlacTags.reading(inFileData: prefix)
        if DownloadCompanion.FlacTags.matches(fields, inFileData: prefix) { return .already }
        let hadCover = !(current.cover?.isEmpty ?? true)

        guard let plan = DownloadCompanion.FlacTags.rewritingMetadata(prefix: prefix,
                                                                      fields: fields) else { return .failed }
        let newHead = [UInt8](plan.metadata.prefix(4))
        guard newHead == [0x66, 0x4C, 0x61, 0x43] else { return .failed }

        guard await streamRewrite(fileURL: fileURL, header: plan.metadata,
                                  copyFrom: plan.audioStart, suffix: "flac") else { return .failed }
        return hadCover ? .replaced : .added
    }






    private static func streamRewrite(fileURL: URL, header: Data,
                                      copyFrom: Int, suffix: String) async -> Bool {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: fileURL.path),
              let size = attrs[.size] as? Int64, size > 0,
              Int64(copyFrom) <= size,
              let source = try? FileHandle(forReadingFrom: fileURL) else { return false }
        defer { try? source.close() }

        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".tags-\(UUID().uuidString).\(suffix)")
        fm.createFile(atPath: tempURL.path, contents: nil)
        guard let sink = try? FileHandle(forWritingTo: tempURL) else {
            try? fm.removeItem(at: tempURL)
            return false
        }
        do {
            try sink.write(contentsOf: header)
            try source.seek(toOffset: UInt64(copyFrom))
            while true {
                guard let chunk = try source.read(upToCount: 1 << 20), !chunk.isEmpty else { break }
                try sink.write(contentsOf: chunk)
            }
            try sink.synchronize()
            try sink.close()
        } catch {
            try? sink.close()
            try? fm.removeItem(at: tempURL)
            return false
        }


        let expected = Int64(header.count) + (size - Int64(copyFrom))
        guard let written = (try? fm.attributesOfItem(atPath: tempURL.path))?[.size] as? Int64,
              written == expected else {
            try? fm.removeItem(at: tempURL)
            return false
        }

        do {
            _ = try fm.replaceItemAt(fileURL, withItemAt: tempURL)
            return true
        } catch {
            try? fm.removeItem(at: tempURL)
            return false
        }
    }



    static func container(of fileURL: URL) -> DownloadCompanion.AudioContainer {
        guard let prefix = firstBytes(of: fileURL, count: 4096) else { return .unknown }
        return DownloadCompanion.AudioSniff.container(prefix: prefix)
    }


    static func canWriteTags(fileURL: URL) -> Bool {
        container(of: fileURL).canWriteTags
    }




    static func readFields(fileURL: URL) async -> DownloadCompanion.ID3Tags.Fields? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        switch container(of: fileURL) {
        case .mp3:
            guard let head = firstBytes(of: fileURL, count: 10),
                  let length = DownloadCompanion.ID3Tags.tagLength(headBytes: head) else { return nil }
            guard length > 0 else { return DownloadCompanion.ID3Tags.Fields() }
            guard let tag = firstBytes(of: fileURL, count: length), tag.count == length else { return nil }
            return DownloadCompanion.ID3Tags.reading(inFileData: Data(tag))
        case .flac:



            let need = flacMetadataLength(fileURL: fileURL) ?? metadataProbeLimit
            guard let prefix = firstBytes(of: fileURL, count: need) else { return nil }
            return DownloadCompanion.FlacTags.reading(inFileData: Data(prefix))
        case .m4a:
            return await readM4A(fileURL: fileURL)
        case .ogg, .wav, .ape, .unknown:
            return nil
        }
    }


    static let metadataProbeLimit = 16 << 20






    static func flacMetadataLength(fileURL: URL) -> Int? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        guard let magic = try? handle.read(upToCount: 4), [UInt8](magic) == Array("fLaC".utf8) else {
            return nil
        }
        var total = 4
        var last = false
        var guardCount = 0
        while !last {
            guardCount += 1
            guard guardCount <= 64 else { return nil }
            guard let header = try? handle.read(upToCount: 4), header.count == 4 else { return nil }
            let bytes = [UInt8](header)
            last = (bytes[0] & 0x80) != 0
            let length = (Int(bytes[1]) << 16) | (Int(bytes[2]) << 8) | Int(bytes[3])
            total += 4 + length
            guard total <= metadataProbeLimit else { return metadataProbeLimit }
            if !last, (try? handle.seek(toOffset: UInt64(total))) == nil { return nil }
        }
        return total
    }

    private static func readM4A(fileURL: URL) async -> DownloadCompanion.ID3Tags.Fields? {
        let asset = AVURLAsset(url: fileURL)
        guard let items = try? await asset.load(.metadata) else { return nil }
        var out = DownloadCompanion.ID3Tags.Fields()
        for item in items {
            if isArtworkItem(item) {
                if out.cover == nil, let data = item.dataValue, !data.isEmpty { out.cover = data }
                continue
            }
            let key = item.key as? String
            if item.keySpace == .common, let key {
                switch key {
                case AVMetadataKey.commonKeyTitle.rawValue:
                    if let text = item.stringValue, out.title.isEmpty { out.title = text }
                case AVMetadataKey.commonKeyArtist.rawValue:
                    if let text = item.stringValue, out.artist.isEmpty { out.artist = text }
                case AVMetadataKey.commonKeyAlbumName.rawValue:
                    if let text = item.stringValue, out.album.isEmpty { out.album = text }
                default:
                    break
                }
                continue
            }
            if item.keySpace == .iTunes, key == AVMetadataKey.iTunesMetadataKeyLyrics.rawValue,
               let text = item.stringValue, !text.isEmpty {
                out.lyrics = text
            }
        }
        return out
    }



    private static func writeM4A(fileURL: URL, fields: DownloadCompanion.ID3Tags.Fields)
        async -> CoverEmbedOutcome {
        let fm = FileManager.default
        let asset = AVURLAsset(url: fileURL)
        let existing = (try? await asset.load(.metadata)) ?? []

        let replaced = replacedCommonKeys(fields)
        var hadCover = false
        var items: [AVMetadataItem] = []
        var sameAsWanted = true

        for item in existing {
            if isArtworkItem(item) {
                hadCover = true
                if let data = item.dataValue, let cover = fields.cover, data == cover {

                } else {
                    sameAsWanted = false
                }
                continue
            }
            if let key = item.key as? String, replaced.contains(key), item.keySpace == .common {

                if let want = wantedText(for: key, fields: fields),
                   item.stringValue != want {
                    sameAsWanted = false
                }
                continue
            }
            if let copy = mutableCopy(of: item) { items.append(copy) }
        }
        if hadCover == false, fields.cover != nil { sameAsWanted = false }
        if sameAsWanted { return .already }


        func addText(_ key: AVMetadataKey, _ value: String) {
            let text = value.replacingOccurrences(of: "\u{0000}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let item = AVMutableMetadataItem()
            item.keySpace = AVMetadataKeySpace.common
            item.key = key.rawValue as NSString
            item.value = text as NSString
            items.append(item)
        }
        addText(.commonKeyTitle, fields.title)
        addText(.commonKeyArtist, fields.artist)
        addText(.commonKeyAlbumName, fields.album)

        if let cover = fields.cover, !cover.isEmpty {
            let artwork = AVMutableMetadataItem()
            artwork.keySpace = AVMetadataKeySpace.common
            artwork.key = AVMetadataKey.commonKeyArtwork.rawValue as NSString
            artwork.value = cover as NSData

            if cover.starts(with: [0xFF, 0xD8, 0xFF]) {
                artwork.dataType = kCMMetadataBaseDataType_JPEG as String
            } else if cover.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
                artwork.dataType = kCMMetadataBaseDataType_PNG as String
            }
            items.append(artwork)
        }

        if let lyrics = fields.lyrics,
           !DownloadCompanion.ID3Tags.trim(lyrics).isEmpty {
            let item = AVMutableMetadataItem()
            item.keySpace = AVMetadataKeySpace.iTunes
            item.key = AVMetadataKey.iTunesMetadataKeyLyrics.rawValue as NSString
            item.value = DownloadCompanion.ID3Tags.trim(lyrics) as NSString
            items.append(item)
        }

        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".tags-\(UUID().uuidString).m4a")
        defer { try? fm.removeItem(at: tempURL) }

        guard let session = AVAssetExportSession(asset: asset,
                                                 presetName: AVAssetExportPresetPassthrough),
              session.supportedFileTypes.contains(.m4a) else { return .failed }
        session.outputURL = tempURL
        session.outputFileType = .m4a
        session.metadata = items
        session.shouldOptimizeForNetworkUse = false

        let finished = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            session.exportAsynchronously {
                continuation.resume(returning: session.status == .completed)
            }
        }
        guard finished, await isReadableAudioFile(tempURL) else { return .failed }

        do {
            _ = try fm.replaceItemAt(fileURL, withItemAt: tempURL)
            return hadCover ? .replaced : .added
        } catch {
            return .failed
        }
    }


    private static func replacedCommonKeys(_ fields: DownloadCompanion.ID3Tags.Fields) -> Set<String> {
        var keys: Set<String> = []
        if !DownloadCompanion.ID3Tags.trim(fields.title).isEmpty {
            keys.insert(AVMetadataKey.commonKeyTitle.rawValue)
        }
        if !DownloadCompanion.ID3Tags.trim(fields.artist).isEmpty {
            keys.insert(AVMetadataKey.commonKeyArtist.rawValue)
        }
        if !DownloadCompanion.ID3Tags.trim(fields.album).isEmpty {
            keys.insert(AVMetadataKey.commonKeyAlbumName.rawValue)
        }
        return keys
    }

    private static func wantedText(for key: String,
                                   fields: DownloadCompanion.ID3Tags.Fields) -> String? {
        switch key {
        case AVMetadataKey.commonKeyTitle.rawValue:
            return DownloadCompanion.ID3Tags.trim(fields.title)
        case AVMetadataKey.commonKeyArtist.rawValue:
            return DownloadCompanion.ID3Tags.trim(fields.artist)
        case AVMetadataKey.commonKeyAlbumName.rawValue:
            return DownloadCompanion.ID3Tags.trim(fields.album)
        default:
            return nil
        }
    }


    private static func isArtworkItem(_ item: AVMetadataItem) -> Bool {
        item.commonKey == .commonKeyArtwork
            || (item.keySpace == .common
                && (item.key as? String) == AVMetadataKey.commonKeyArtwork.rawValue)
    }


    private static func mutableCopy(of item: AVMetadataItem) -> AVMutableMetadataItem? {
        guard let key = item.key, let space = item.keySpace else { return nil }
        let copy = AVMutableMetadataItem()
        copy.keySpace = space
        copy.key = key
        copy.value = item.value
        copy.dataType = item.dataType
        return copy
    }




    private static func makeMetadata(title: String, artist: String, album: String,
                                     coverData: Data?, lyrics: String) -> [AVMetadataItem] {
        var items: [AVMetadataItem] = []

        func addCommonText(_ key: AVMetadataKey, _ value: String) {
            let text = value.replacingOccurrences(of: "\u{0000}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let item = AVMutableMetadataItem()
            item.keySpace = AVMetadataKeySpace.common
            item.key = key.rawValue as NSString
            item.value = text as NSString
            items.append(item)
        }

        addCommonText(.commonKeyTitle, title)
        addCommonText(.commonKeyArtist, artist)
        addCommonText(.commonKeyAlbumName, album)

        if let coverData, !coverData.isEmpty {
            let item = AVMutableMetadataItem()
            item.keySpace = AVMetadataKeySpace.common
            item.key = AVMetadataKey.commonKeyArtwork.rawValue as NSString
            item.value = coverData as NSData

            if coverData.starts(with: [0xFF, 0xD8, 0xFF]) {
                item.dataType = kCMMetadataBaseDataType_JPEG as String
            } else if coverData.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
                item.dataType = kCMMetadataBaseDataType_PNG as String
            }
            items.append(item)
        }

        let lyricsText = lyrics.replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !lyricsText.isEmpty {
            let item = AVMutableMetadataItem()
            item.keySpace = AVMetadataKeySpace.iTunes
            item.key = AVMetadataKey.iTunesMetadataKeyLyrics.rawValue as NSString
            item.value = lyricsText as NSString
            items.append(item)
        }

        return items
    }





    private static func isReadableAudioFile(_ url: URL) async -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path),
              let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int64,
              size > 0 else { return false }
        do {
            let playable = try await AVURLAsset(url: url).load(.isPlayable)
            return playable
        } catch {
            return false
        }
    }








    private static func stripID3v2(from data: Data) -> Data {
        guard data.count >= 10 else { return data }
        let header = [UInt8](data.prefix(10))

        guard header[0] == 0x49, header[1] == 0x44, header[2] == 0x33 else { return data }

        let version = header[3]
        var tagSize = 0
        if version < 3 {

            tagSize = (Int(header[6] & 0x7F) << 14)
                | (Int(header[7] & 0x7F) << 7)
                | Int(header[8] & 0x7F)
        } else {
            tagSize = (Int(header[6] & 0x7F) << 21)
                | (Int(header[7] & 0x7F) << 14)
                | (Int(header[8] & 0x7F) << 7)
                | Int(header[9] & 0x7F)
        }

        var total = 10 + tagSize

        if version >= 4, header[5] & 0x10 != 0 { total += 10 }
        guard total >= 10, total < data.count else { return Data() }
        return data.subdata(in: total..<data.count)
    }


    private static func firstBytes(of url: URL, count: Int) -> [UInt8]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return [UInt8](handle.readData(ofLength: count))
    }
}

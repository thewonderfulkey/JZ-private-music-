import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 写回纯逻辑的取证测试（v3-M5 S3-6/S3-7，FR-LIB-005/006）。
/// 每个容器都必须证明「音频体一字节不改」——拿改写前后的音频体字节直接比，不只信读标签。
final class TagWritebackTests: XCTestCase {
    // MARK: - 夹具

    private func fixtureURL(_ name: String, _ ext: String) throws -> URL {
        let url = Bundle.module.url(forResource: name, withExtension: ext,
                                    subdirectory: "Fixtures/Tags")
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Tags")
        return try XCTUnwrap(url, "缺少夹具 \(name).\(ext)")
    }

    private func fixture(_ name: String, _ ext: String) throws -> Data {
        try Data(contentsOf: try fixtureURL(name, ext))
    }

    private func coverFixture() throws -> Data {
        try fixture("cover", "jpg")
    }

    private func fields(for container: AudioContainer) throws -> TagFieldSet {
        TagFieldSet(title: "晴天", artist: "周杰伦", album: "叶惠美",
                    lyrics: "第一行歌词\n第二行歌词", coverData: try coverFixture(),
                    container: container, duration: 1)
    }

    private func rewritten(_ data: Data, _ fields: TagFieldSet,
                           file: StaticString = #filePath, line: UInt = #line) -> Data? {
        switch TagContainerEditor.rewrite(data, fields: fields) {
        case .rewritten(let output):
            return output
        case .sidecarOnly:
            XCTFail("应当原地写，实际 sidecarOnly", file: file, line: line)
            return nil
        case .failed(let reason):
            XCTFail("写回失败：\(reason)", file: file, line: line)
            return nil
        }
    }

    private func body(_ data: Data, _ container: AudioContainer) -> Data? {
        guard let range = TagContainerEditor.audioBodyRange(data, container: container) else {
            return nil
        }
        return TagBytes.slice(data, range)
    }

    private let inPlaceFixtures: [(String, AudioContainer)] = [
        ("tag_fixture", .mp3), ("tag_fixture", .flac), ("tag_fixture", .m4a),
        ("tag_fixture_moov_tail", .m4a)
    ]

    // MARK: - 嗅探 / 区间

    func testSniffContainerRecognizesFixtures() throws {
        XCTAssertEqual(TagContainerEditor.sniffContainer(try fixture("tag_fixture", "mp3")), .mp3)
        XCTAssertEqual(TagContainerEditor.sniffContainer(try fixture("tag_fixture", "flac")), .flac)
        XCTAssertEqual(TagContainerEditor.sniffContainer(try fixture("tag_fixture", "m4a")), .m4a)
        XCTAssertEqual(TagContainerEditor.sniffContainer(
            try fixture("tag_fixture_moov_tail", "m4a")), .m4a)
        XCTAssertEqual(TagContainerEditor.sniffContainer(try fixture("tag_fixture", "wav")), .wav)
        XCTAssertEqual(TagContainerEditor.sniffContainer(try coverFixture()), .unknown)
        XCTAssertEqual(TagContainerEditor.sniffContainer(Data()), .unknown)
        XCTAssertEqual(TagContainerEditor.sniffContainer(Data("hello".utf8)), .unknown)
    }

    func testAudioBodyRangeOnlyForInPlaceContainers() throws {
        for (name, container) in inPlaceFixtures {
            let data = try fixture(name, container.fileExtension)
            XCTAssertNotNil(TagContainerEditor.audioBodyRange(data, container: container),
                            "\(container) 应能定义音频体区间")
        }
        for container in [AudioContainer.wav, .ogg, .ape, .aac, .unknown] {
            XCTAssertNil(TagContainerEditor.audioBodyRange(Data([0, 1, 2]), container: container))
        }
    }

    // MARK: - 真机导入夹具（ffmpeg 生成的 ID3v2.4 + 中文标签）写回

    func testRealImportMP3WritebackRoundTripsAndKeepsAudioBody() throws {
        let original = try fixture("import_real_01", "mp3")
        let input = TagFieldSet(title: "导入测试一X", artist: "测试歌手甲", album: "导入专辑",
                                container: .mp3, duration: 3)
        switch TagWriteback.write(original, fields: input) {
        case .rewritten(let output):
            let before = try XCTUnwrap(body(original, .mp3))
            let after = try XCTUnwrap(body(output, .mp3))
            XCTAssertEqual(before, after, "真机导入的 mp3 写回改动了音频体")
            let facts = TagContainerEditor.readFacts(output)
            XCTAssertEqual(facts.title, "导入测试一X")
            XCTAssertEqual(facts.artist, "测试歌手甲")
            XCTAssertEqual(facts.album, "导入专辑")
        case .failed(let reason):
            XCTFail("真机导入夹具写回失败：\(reason)")
        case .sidecarOnly:
            XCTFail("mp3 应原地写，实际 sidecarOnly")
        }
    }

    // MARK: - 音频体一字节不改

    func testMP3RewriteKeepsAudioBody() throws {
        let original = try fixture("tag_fixture", "mp3")
        let input = try fields(for: .mp3)
        guard let output = rewritten(original, input) else { return }
        let before = try XCTUnwrap(body(original, .mp3))
        let after = try XCTUnwrap(body(output, .mp3))
        XCTAssertFalse(before.isEmpty)
        XCTAssertEqual(before, after, "MP3 音频帧被改动了")
    }

    func testFLACRewriteKeepsAudioBodyAndStreamInfo() throws {
        let original = try fixture("tag_fixture", "flac")
        let input = try fields(for: .flac)
        guard let output = rewritten(original, input) else { return }
        let before = try XCTUnwrap(body(original, .flac))
        let after = try XCTUnwrap(body(output, .flac))
        XCTAssertFalse(before.isEmpty)
        XCTAssertEqual(before, after, "FLAC 音频帧被改动了")

        let oldLayout = try XCTUnwrap(FLACTagCodec.parse(original))
        let newLayout = try XCTUnwrap(FLACTagCodec.parse(output))
        let oldInfo = try XCTUnwrap(FLACTagCodec.streamInfo(oldLayout))
        let newInfo = try XCTUnwrap(FLACTagCodec.streamInfo(newLayout))
        XCTAssertEqual(oldInfo, newInfo, "STREAMINFO 必须原样保留")
        XCTAssertEqual(oldLayout.blocks.first?.type, FLACTagCodec.streamInfoType,
                       "STREAMINFO 必须是第一个块")
        XCTAssertEqual(oldLayout.blocks.first?.payload, oldInfo)
    }

    func testM4ARewriteKeepsMdatPayload() throws {
        let input = try fields(for: .m4a)
        for (name, container) in [("tag_fixture", AudioContainer.m4a),
                                   ("tag_fixture_moov_tail", AudioContainer.m4a)] {
            let original = try fixture(name, "m4a")
            guard let output = rewritten(original, input) else { return }
            let before = try XCTUnwrap(body(original, container))
            let after = try XCTUnwrap(body(output, container))
            XCTAssertFalse(before.isEmpty)
            XCTAssertEqual(before, after, "\(name): mdat payload 被改动了")

            let oldRange = try XCTUnwrap(TagContainerEditor.audioBodyRange(original, container: container))
            let newRange = try XCTUnwrap(TagContainerEditor.audioBodyRange(output, container: container))
            if name == "tag_fixture" {
                XCTAssertNotEqual(newRange.lowerBound, oldRange.lowerBound,
                                  "moov 在 mdat 之前时 mdat 位置必须随 moov 尺寸移动")
            } else {
                XCTAssertEqual(newRange.lowerBound, oldRange.lowerBound,
                               "moov 在 mdat 之后时 mdat 位置不能变")
            }
        }
    }

    func testMP3UnknownFrameAndID3v1TailPreserved() throws {
        let original = try fixture("tag_fixture", "mp3")
        let oldTag = try XCTUnwrap(ID3TagCodec.parse(original))
        let oldFrames = try XCTUnwrap(oldTag.frames)
        let oldEncoder = try XCTUnwrap(oldFrames.first { $0.id == "TSSE" })
        var withV1 = original
        var v1 = Data("TAG".utf8)
        v1.append(Data(repeating: 0x00, count: 125))
        withV1.append(v1)

        let input = try fields(for: .mp3)
        guard let output = rewritten(withV1, input) else { return }
        let newTag = try XCTUnwrap(ID3TagCodec.parse(output))
        let newFrames = try XCTUnwrap(newTag.frames)
        let newEncoder = newFrames.filter { $0.id == "TSSE" }
        XCTAssertEqual(newEncoder.count, 1, "未知帧 TSSE 应保留且只有一份")
        XCTAssertEqual(newEncoder.first?.payload, oldEncoder.payload, "未知帧内容必须逐字节保留")
        XCTAssertEqual(newTag.version, 3, "重写统一输出 ID3v2.3")

        let tail = try XCTUnwrap(TagBytes.slice(output, (output.count - 128)..<output.count))
        XCTAssertEqual(tail, v1, "ID3v1 尾巴必须原样保留")
        XCTAssertEqual(try XCTUnwrap(body(output, .mp3)), try XCTUnwrap(body(withV1, .mp3)))

        let facts = TagContainerEditor.readFacts(output)
        XCTAssertEqual(facts.title, "晴天")
    }

    func testFLACUnknownCommentPreserved() throws {
        let original = try fixture("tag_fixture", "flac")
        let oldLayout = try XCTUnwrap(FLACTagCodec.parse(original))
        let oldCommentBlock = try XCTUnwrap(oldLayout.blocks.first { $0.type == 4 })
        let oldPairs = try XCTUnwrap(FLACTagCodec.comments(oldCommentBlock.payload)).pairs
        let oldEncoder = try XCTUnwrap(oldPairs.first { $0.key.uppercased() == "ENCODER" })

        let input = try fields(for: .flac)
        guard let output = rewritten(original, input) else { return }
        let newLayout = try XCTUnwrap(FLACTagCodec.parse(output))
        let newCommentBlock = try XCTUnwrap(newLayout.blocks.first { $0.type == 4 })
        let newPairs = try XCTUnwrap(FLACTagCodec.comments(newCommentBlock.payload)).pairs
        XCTAssertEqual(newPairs.filter { $0.key.uppercased() == "ENCODER" }.count, 1)
        XCTAssertEqual(newPairs.first { $0.key.uppercased() == "ENCODER" }?.value, oldEncoder.value)
        XCTAssertEqual(newPairs.filter { $0.key.uppercased() == "TITLE" }.count, 1)
        XCTAssertEqual(newPairs.filter { $0.key.uppercased() == "LYRICS" }.count, 1)
        let covers = newLayout.blocks.filter { block in
            block.type == 6 && FLACTagCodec.isFrontCover(block.payload)
        }
        XCTAssertEqual(covers.count, 1, "前封面只应有一份")
    }

    func testM4AExistingMetadataItemPreserved() throws {
        let original = try fixture("tag_fixture", "m4a")
        let oldItems = try XCTUnwrap(ilstItems(original))
        let oldToo = try XCTUnwrap(oldItems.first { $0.isType([0xA9] + Array("too".utf8)) })
        let oldRaw = try XCTUnwrap(MP4Atoms.raw(original, oldToo))

        let input = try fields(for: .m4a)
        guard let output = rewritten(original, input) else { return }
        let newItems = try XCTUnwrap(ilstItems(output))
        let newToo = try XCTUnwrap(newItems.first { $0.isType([0xA9] + Array("too".utf8)) })
        XCTAssertEqual(try XCTUnwrap(MP4Atoms.raw(output, newToo)), oldRaw,
                       "未知 ilst item 必须原样保留")
        XCTAssertEqual(newItems.filter { $0.isType(MP4TagCodec.titleKey) }.count, 1)
        XCTAssertEqual(newItems.filter { $0.isType(MP4TagCodec.coverKey) }.count, 1)
    }

    // MARK: - 回读字段 / 封面字节 / 时长

    func testReadFactsEqualsInputFields() throws {
        for (name, container) in inPlaceFixtures {
            let original = try fixture(name, container.fileExtension)
            let input = try fields(for: container)
            guard let output = rewritten(original, input) else { return }
            let facts = TagContainerEditor.readFacts(output)
            XCTAssertEqual(facts.title, input.title, "\(name)/\(container) title")
            XCTAssertEqual(facts.artist, input.artist, "\(name)/\(container) artist")
            XCTAssertEqual(facts.album, input.album, "\(name)/\(container) album")
            XCTAssertEqual(facts.lyrics, input.lyrics, "\(name)/\(container) lyrics")
            XCTAssertTrue(facts.hasCover, "\(name)/\(container) 封面")
            XCTAssertFalse(facts.unreadable, "\(name)/\(container) 不该 unreadable")
            XCTAssertEqual(facts.container, container)
        }
    }

    func testCoverBytesRoundTrip() throws {
        let cover = try coverFixture()
        let input = try fields(for: .mp3)
        for (name, container) in inPlaceFixtures {
            let original = try fixture(name, container.fileExtension)
            guard let output = rewritten(original, input) else { return }
            let parsed: TagFileFields
            switch container {
            case .mp3: parsed = MP3TagContainer.read(output)
            case .flac: parsed = FLACTagContainer.read(output)
            case .m4a: parsed = MP4TagContainer.read(output)
            default: parsed = TagFileFields()
            }
            XCTAssertEqual(parsed.cover, cover, "\(name)/\(container) 封面字节必须一致")
        }
    }

    func testDurationMatchesFixtureAndStaysUnchanged() throws {
        for (name, container) in inPlaceFixtures {
            let original = try fixture(name, container.fileExtension)
            let before = TagContainerEditor.readFacts(original)
            let duration = try XCTUnwrap(before.duration, "\(name) 应能读出时长")
            XCTAssertEqual(duration, 1.0, accuracy: 0.2, "\(name) 夹具是 1 秒")
            let input = try fields(for: container)
            guard let output = rewritten(original, input) else { return }
            let after = TagContainerEditor.readFacts(output)
            XCTAssertEqual(try XCTUnwrap(after.duration), duration, accuracy: 0.001,
                           "\(name) 写回不能改时长")
        }
    }

    // MARK: - 幂等

    func testRewriteIsIdempotent() throws {
        for (name, container) in inPlaceFixtures {
            let original = try fixture(name, container.fileExtension)
            let input = try fields(for: container)
            guard let first = rewritten(original, input) else { return }
            guard let second = rewritten(first, input) else { return }
            XCTAssertEqual(body(first, container), body(original, container),
                           "\(name) 第一次写回改了音频体")
            XCTAssertEqual(body(second, container), body(original, container),
                           "\(name) 第二次写回改了音频体")
            let facts = TagContainerEditor.readFacts(second)
            XCTAssertEqual(facts.title, input.title)
            XCTAssertEqual(facts.artist, input.artist)
            XCTAssertEqual(facts.album, input.album)
            XCTAssertEqual(facts.lyrics, input.lyrics)
            XCTAssertEqual(tagItemCounts(second, container: container), [1, 1, 1, 1],
                           "\(name) 标签重复叠加了")
        }
    }

    /// [title, artist/album, lyrics, cover] 各受管标签数量（必需都 == 1）。
    private func tagItemCounts(_ data: Data, container: AudioContainer) -> [Int] {
        switch container {
        case .mp3:
            let frames = ID3TagCodec.parse(data)?.frames ?? []
            return [frames.filter { $0.id == "TIT2" }.count,
                    frames.filter { $0.id == "TPE1" }.count,
                    frames.filter { $0.id == "USLT" }.count,
                    frames.filter { $0.id == "APIC" }.count]
        case .flac:
            let blocks = FLACTagCodec.parse(data)?.blocks ?? []
            let pairs = blocks.filter { $0.type == 4 }
                .compactMap { FLACTagCodec.comments($0.payload)?.pairs }
                .flatMap { $0 }
            let covers = blocks.filter { block in
                block.type == 6 && FLACTagCodec.isFrontCover(block.payload)
            }
            return [pairs.filter { $0.key.uppercased() == "TITLE" }.count,
                    pairs.filter { $0.key.uppercased() == "ARTIST" }.count,
                    pairs.filter { $0.key.uppercased() == "LYRICS" }.count,
                    covers.count]
        case .m4a:
            let items = ilstItems(data) ?? []
            return [items.filter { $0.isType(MP4TagCodec.titleKey) }.count,
                    items.filter { $0.isType(MP4TagCodec.artistKey) }.count,
                    items.filter { $0.isType(MP4TagCodec.lyricsKey) }.count,
                    items.filter { $0.isType(MP4TagCodec.coverKey) }.count]
        default:
            return [-1, -1, -1, -1]
        }
    }

    // MARK: - M4A chunk offset

    func testM4AStcoShiftedWhenMoovMovesMdat() throws {
        let original = try fixture("tag_fixture", "m4a")
        let input = try fields(for: .m4a)
        guard let output = rewritten(original, input) else { return }

        let oldOffsets = try XCTUnwrap(chunkOffsets(original))
        let newOffsets = try XCTUnwrap(chunkOffsets(output))
        XCTAssertEqual(oldOffsets.count, newOffsets.count)
        let oldMdat = try XCTUnwrap(mdatPayloadRange(original))
        let newMdat = try XCTUnwrap(mdatPayloadRange(output))
        let shift = newMdat.lowerBound - oldMdat.lowerBound
        XCTAssertNotEqual(shift, 0, "夹具是 faststart（moov 在 mdat 前），必须发生移位")
        for index in oldOffsets.indices {
            XCTAssertEqual(newOffsets[index], oldOffsets[index] + shift,
                           "stco 第 \(index) 项没有整体加 delta")
        }
        // 采样表其它项不能变
        for table in ["stts", "stsc", "stsz"] {
            let oldTable = try XCTUnwrap(nestedAtom(original, ["moov", "trak", "mdia",
                                                               "minf", "stbl", table]))
            let newTable = try XCTUnwrap(nestedAtom(output, ["moov", "trak", "mdia",
                                                             "minf", "stbl", table]))
            XCTAssertEqual(try XCTUnwrap(MP4Atoms.raw(original, oldTable)).count,
                           try XCTUnwrap(MP4Atoms.raw(output, newTable)).count,
                           "\(table) 尺寸不该变")
        }
    }

    func testM4AStcoUnchangedWhenMoovAfterMdat() throws {
        let original = try fixture("tag_fixture_moov_tail", "m4a")
        let input = try fields(for: .m4a)
        guard let output = rewritten(original, input) else { return }
        XCTAssertEqual(try XCTUnwrap(chunkOffsets(original)),
                       try XCTUnwrap(chunkOffsets(output)),
                       "moov 在 mdat 之后时 chunk offset 不能加 delta")
        XCTAssertEqual(try XCTUnwrap(mdatPayloadRange(original)),
                       try XCTUnwrap(mdatPayloadRange(output)))
    }

    private func mdatPayloadRange(_ data: Data) throws -> Range<Int> {
        let top = try XCTUnwrap(MP4Atoms.parse(data, from: 0, to: data.count))
        let mdat = try XCTUnwrap(MP4Atoms.find(top, "mdat"))
        return mdat.payloadStart..<mdat.end
    }

    private func chunkOffsets(_ data: Data) -> [Int]? {
        let stco = nestedAtom(data, ["moov", "trak", "mdia", "minf", "stbl", "stco"])
            ?? nestedAtom(data, ["moov", "trak", "mdia", "minf", "stbl", "co64"])
        guard let stco, let entryCount = TagBytes.u32BE(data, at: stco.payloadStart + 4),
              entryCount >= 0 else { return nil }
        let isLarge = stco.isType("co64")
        let entrySize = isLarge ? 8 : 4
        var offsets: [Int] = []
        for index in 0..<entryCount {
            let offset = stco.payloadStart + 8 + index * entrySize
            if isLarge {
                guard let raw = TagBytes.u64BE(data, at: offset), raw <= UInt64(Int.max) else {
                    return nil
                }
                offsets.append(Int(raw))
            } else {
                guard let raw = TagBytes.u32BE(data, at: offset) else { return nil }
                offsets.append(raw)
            }
        }
        return offsets
    }

    private func nestedAtom(_ data: Data, _ path: [String]) -> MP4Atom? {
        var start = 0
        var end = data.count
        var result: MP4Atom?
        for name in path {
            guard let atoms = MP4Atoms.parse(data, from: start, to: end),
                  let atom = MP4Atoms.find(atoms, name) else { return nil }
            result = atom
            start = atom.payloadStart
            end = atom.end
        }
        return result
    }

    private func ilstItems(_ data: Data) -> [MP4Atom]? {
        guard let meta = nestedAtom(data, ["moov", "udta", "meta"]),
              let first = TagBytes.u32BE(data, at: meta.payloadStart) else { return nil }
        let childrenStart = first == 0 ? meta.payloadStart + 4 : meta.payloadStart
        guard let metaChildren = MP4Atoms.parse(data, from: childrenStart, to: meta.end),
              let ilst = MP4Atoms.find(metaChildren, "ilst") else { return nil }
        return MP4Atoms.parse(data, from: ilst.payloadStart, to: ilst.end)
    }

    // MARK: - 旁车 / 失败 / 不崩

    func testWavIsSidecarOnly() throws {
        let wav = try fixture("tag_fixture", "wav")
        let input = try fields(for: .wav)
        XCTAssertEqual(TagContainerEditor.rewrite(wav, fields: input), .sidecarOnly)
        let facts = TagContainerEditor.readFacts(wav)
        XCTAssertEqual(facts.container, .wav)
        XCTAssertFalse(facts.unreadable)
        XCTAssertNil(facts.duration)
    }

    func testEmptyFieldSetDoesNotRewriteBytes() throws {
        let empty = TagFieldSet(title: "", artist: "", album: "", lyrics: nil,
                                coverData: nil, container: .mp3)
        for (name, container) in inPlaceFixtures {
            let original = try fixture(name, container.fileExtension)
            guard case .rewritten(let output) = TagContainerEditor.rewrite(original, fields: empty)
            else {
                XCTFail("\(name) 空字段集应原样返回")
                continue
            }
            XCTAssertEqual(output, original, "\(name) 空字段集不该改字节")
        }
    }

    func testCorruptedInPlaceContainersFail() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let flac = try fixture("tag_fixture", "flac")
        let m4a = try fixture("tag_fixture", "m4a")
        let input = try fields(for: .mp3)
        let corrupted: [(String, Data, AudioContainer)] = [
            ("截断 MP3 标签头", try XCTUnwrap(TagBytes.slice(mp3, 0..<20)), .mp3),
            ("截断 FLAC 块链", try XCTUnwrap(TagBytes.slice(flac, 0..<100)), .flac),
            ("截断 M4A atom", try XCTUnwrap(TagBytes.slice(m4a, 0..<60)), .m4a)
        ]
        for (label, data, container) in corrupted {
            XCTAssertEqual(TagContainerEditor.sniffContainer(data), container,
                           "\(label) 仍应按文件头认成 \(container)")
            switch TagContainerEditor.rewrite(data, fields: input) {
            case .failed:
                break
            case .rewritten:
                XCTFail("\(label) 应失败（解析不了），不许瞎写")
            case .sidecarOnly:
                XCTFail("\(label) 是 \(container)，不该只写旁车")
            }
        }
    }

    func testGarbageAndRandomBytesNeverCrash() throws {
        let input = try fields(for: .mp3)
        var blobs: [Data] = [Data(), Data("ID3".utf8), Data("fLaC".utf8),
                             Data("ID3".utf8) + Data(repeating: 0xFF, count: 64),
                             Data("fLaC".utf8) + Data(repeating: 0x7F, count: 64),
                             Data([0, 0, 0, 32]) + Data("ftyp".utf8) + Data(repeating: 0, count: 20)]
        blobs.append(Data((0..<256).map { UInt8(($0 &* 37 &+ 11) % 256) }))
        for blob in blobs {
            switch TagContainerEditor.rewrite(blob, fields: input) {
            case .sidecarOnly, .failed:
                break
            case .rewritten(let output):
                XCTFail("随机/垃圾字节不该被写回（输入 \(blob.count) 字节，输出 \(output.count) 字节）")
            }
        }
    }

    func testReadFactsUnreadableForBrokenFiles() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let truncated = try XCTUnwrap(TagBytes.slice(mp3, 0..<20))
        let brokenMP3 = TagContainerEditor.readFacts(truncated)
        XCTAssertTrue(brokenMP3.unreadable)
        XCTAssertEqual(brokenMP3.container, .mp3)

        let flac = try fixture("tag_fixture", "flac")
        let brokenFLAC = TagContainerEditor.readFacts(try XCTUnwrap(TagBytes.slice(flac, 0..<100)))
        XCTAssertTrue(brokenFLAC.unreadable)

        let random = TagContainerEditor.readFacts(Data((0..<64).map { UInt8(($0 &* 7) & 0xFF) }))
        XCTAssertTrue(random.unreadable)
        XCTAssertEqual(random.container, .unknown)
    }

    // MARK: - 写回编排（TagWriteback）

    func testWritebackOrchestratesAndVerifies() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let input = try fields(for: .mp3)
        switch TagWriteback.write(mp3, fields: input) {
        case .rewritten(let output):
            let facts = TagContainerEditor.readFacts(output)
            XCTAssertEqual(facts.title, input.title)
            XCTAssertEqual(facts.lyrics, input.lyrics)
            XCTAssertTrue(facts.hasCover)
            XCTAssertEqual(body(output, .mp3), body(mp3, .mp3))
        case .sidecarOnly:
            XCTFail("MP3 应当原地写")
        case .failed(let reason):
            XCTFail("写回失败：\(reason)")
        }
    }

    func testWritebackFailsWhenReadBackMismatches() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let input = try fields(for: .mp3)
        let doctored = LocalFileFacts(title: "别的歌名", artist: input.artist,
                                      album: input.album, lyrics: input.lyrics,
                                      duration: 1, hasCover: true, container: .mp3)
        let outcome = TagWriteback.perform(mp3, fields: input, readFacts: { _ in doctored })
        guard case .failed(let reason) = outcome else {
            XCTFail("回读不一致必须失败，实际 \(outcome)")
            return
        }
        XCTAssertTrue(reason.contains("回读不一致"), "失败原因应说明回读不一致：\(reason)")
    }

    func testWritebackFailsWhenAudioBodyWouldChange() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let input = try fields(for: .mp3)
        let range = try XCTUnwrap(TagContainerEditor.audioBodyRange(mp3, container: .mp3))
        var broken = mp3
        let index = broken.startIndex + range.lowerBound
        broken[index] = broken[index] ^ 0xFF
        let outcome = TagWriteback.perform(mp3, fields: input,
                                           edit: { _, _ in .rewritten(broken) })
        guard case .failed(let reason) = outcome else {
            XCTFail("音频体被改动时必须拒绝，实际 \(outcome)")
            return
        }
        XCTAssertTrue(reason.contains("音频体"), "失败原因应说明音频体：\(reason)")
    }

    func testMismatchListUsesPolicyFields() throws {
        let mp3 = try fixture("tag_fixture", "mp3")
        let input = try fields(for: .mp3)
        guard let output = rewritten(mp3, input) else { return }
        let facts = TagContainerEditor.readFacts(output)
        XCTAssertEqual(TagWriteback.mismatches(facts, fields: input), [])

        var doctored = facts
        doctored.title = "别的"
        doctored.album = "别的专辑"
        XCTAssertEqual(TagWriteback.mismatches(doctored, fields: input), [.title, .album])

        let empty = TagFieldSet(title: "", artist: "", album: "", lyrics: nil,
                                coverData: nil, container: .mp3)
        XCTAssertEqual(TagWriteback.mismatches(doctored, fields: empty), [])
    }
}

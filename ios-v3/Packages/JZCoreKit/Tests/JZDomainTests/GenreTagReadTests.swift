import XCTest
import Foundation
import JZCore
@testable import JZDomain

final class GenreTagReadTests: XCTestCase {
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

    private func flacWithGenre(_ genre: String) throws -> Data {
        let original = try fixture("tag_fixture", "flac")
        let layout = try XCTUnwrap(FLACTagCodec.parse(original))
        let streamInfo = try XCTUnwrap(FLACTagCodec.streamInfo(layout))
        let comment = try XCTUnwrap(FLACTagCodec.vorbisComment(
            vendor: "test", pairs: [FLACComment(key: "GENRE", value: genre)]))
        var data = Data("fLaC".utf8)
        appendBlock(type: FLACTagCodec.streamInfoType, payload: streamInfo, last: false, to: &data)
        appendBlock(type: FLACTagCodec.commentType, payload: comment, last: true, to: &data)
        return data
    }

    private func appendBlock(type: Int, payload: Data, last: Bool, to data: inout Data) {
        data.append(UInt8((last ? 0x80 : 0x00) | UInt8(type & 0x7F)))
        let length = payload.count
        data.append(UInt8((length >> 16) & 0xFF))
        data.append(UInt8((length >> 8) & 0xFF))
        data.append(UInt8(length & 0xFF))
        data.append(payload)
    }

    private func mp3WithGenre(_ genre: String) throws -> Data {
        let frame = try XCTUnwrap(ID3TagCodec.textFrame(id: "TCON", text: genre))
        let tag = try XCTUnwrap(ID3TagCodec.v23Tag(frames: [frame]))
        return tag
    }

    private func flacWithGenreAndDate(_ genre: String, _ date: String) throws -> Data {
        let original = try fixture("tag_fixture", "flac")
        let layout = try XCTUnwrap(FLACTagCodec.parse(original))
        let streamInfo = try XCTUnwrap(FLACTagCodec.streamInfo(layout))
        let comment = try XCTUnwrap(FLACTagCodec.vorbisComment(
            vendor: "test", pairs: [FLACComment(key: "GENRE", value: genre),
                                    FLACComment(key: "DATE", value: date)]))
        var data = Data("fLaC".utf8)
        appendBlock(type: FLACTagCodec.streamInfoType, payload: streamInfo, last: false, to: &data)
        appendBlock(type: FLACTagCodec.commentType, payload: comment, last: true, to: &data)
        return data
    }

    private func mp3WithGenreAndDate(_ genre: String, _ date: String) throws -> Data {
        let genreFrame = try XCTUnwrap(ID3TagCodec.textFrame(id: "TCON", text: genre))
        let dateFrame = try XCTUnwrap(ID3TagCodec.textFrame(id: "TDRC", text: date))
        let tag = try XCTUnwrap(ID3TagCodec.v23Tag(frames: [genreFrame, dateFrame]))
        return tag
    }

    private func mp4WithGenreAndDate(_ genre: String, _ date: String) throws -> Data {
        let genreItem = try XCTUnwrap(MP4TagCodec.textItem(key: MP4TagCodec.genreKey, text: genre))
        let dateItem = try XCTUnwrap(MP4TagCodec.textItem(key: MP4TagCodec.yearKey, text: date))
        let ilst = try XCTUnwrap(MP4Atoms.container(type: "ilst", children: [genreItem, dateItem]))
        let hdlr = try XCTUnwrap(MP4TagCodec.handlerAtom())
        var metaPayload = Data([0x00, 0x00, 0x00, 0x00])
        metaPayload.append(hdlr)
        metaPayload.append(ilst)
        let meta = try XCTUnwrap(MP4Atoms.atom(type: "meta", payload: metaPayload))
        let udta = try XCTUnwrap(MP4Atoms.container(type: "udta", children: [meta]))
        let moov = try XCTUnwrap(MP4Atoms.container(type: "moov", children: [udta]))
        let mdat = try XCTUnwrap(MP4Atoms.atom(type: "mdat", payload: Data([0x00, 0x00, 0x00, 0x00])))
        return moov + mdat
    }

    private func mp4WithGenre(_ genre: String) throws -> Data {
        let item = try XCTUnwrap(MP4TagCodec.textItem(key: MP4TagCodec.genreKey, text: genre))
        let ilst = try XCTUnwrap(MP4Atoms.container(type: "ilst", children: [item]))
        let hdlr = try XCTUnwrap(MP4TagCodec.handlerAtom())
        var metaPayload = Data([0x00, 0x00, 0x00, 0x00])
        metaPayload.append(hdlr)
        metaPayload.append(ilst)
        let meta = try XCTUnwrap(MP4Atoms.atom(type: "meta", payload: metaPayload))
        let udta = try XCTUnwrap(MP4Atoms.container(type: "udta", children: [meta]))
        let moov = try XCTUnwrap(MP4Atoms.container(type: "moov", children: [udta]))
        let mdat = try XCTUnwrap(MP4Atoms.atom(type: "mdat", payload: Data([0x00, 0x00, 0x00, 0x00])))
        return moov + mdat
    }

    private func mp4WithNumericGenre(_ code: Int) throws -> Data {
        var payload = Data()
        TagBytes.appendBE32(0, to: &payload)
        TagBytes.appendBE32(0, to: &payload)
        payload.append(UInt8((code >> 8) & 0xFF))
        payload.append(UInt8(code & 0xFF))
        let valueAtom = try XCTUnwrap(MP4Atoms.atom(type: "data", payload: payload))
        let item = try XCTUnwrap(MP4Atoms.atom(type: "gnre", payload: valueAtom))
        let ilst = try XCTUnwrap(MP4Atoms.container(type: "ilst", children: [item]))
        let hdlr = try XCTUnwrap(MP4TagCodec.handlerAtom())
        var metaPayload = Data([0x00, 0x00, 0x00, 0x00])
        metaPayload.append(hdlr)
        metaPayload.append(ilst)
        let meta = try XCTUnwrap(MP4Atoms.atom(type: "meta", payload: metaPayload))
        let udta = try XCTUnwrap(MP4Atoms.container(type: "udta", children: [meta]))
        let moov = try XCTUnwrap(MP4Atoms.container(type: "moov", children: [udta]))
        let mdat = try XCTUnwrap(MP4Atoms.atom(type: "mdat", payload: Data([0x00, 0x00, 0x00, 0x00])))
        return moov + mdat
    }

    // MARK: - 读取

    func testFLACGenreReads() throws {
        let facts = TagContainerEditor.readFacts(try flacWithGenre("Rock"), container: .flac)
        XCTAssertEqual(facts.genre, "Rock")
        XCTAssertEqual(GenreVocabulary.normalize([facts.genre ?? ""]), ["摇滚"])
        XCTAssertEqual(TagContainerEditor.readFacts(try fixture("tag_fixture", "flac"),
                                                    container: .flac).genre, nil)
    }

    func testMP3TCONReadsNumericAndTextGenres() throws {
        let numeric = TagContainerEditor.readFacts(try mp3WithGenre("(17)"), container: .mp3)
        XCTAssertEqual(numeric.genre, "(17)")
        XCTAssertEqual(GenreVocabulary.normalize([numeric.genre ?? ""]), ["摇滚"])
        let text = TagContainerEditor.readFacts(try mp3WithGenre("Blues"), container: .mp3)
        XCTAssertEqual(text.genre, "Blues")
        XCTAssertEqual(GenreVocabulary.normalize([text.genre ?? ""]), ["蓝调"])
    }

    func testMP4GenreReadsTextAtom() throws {
        let facts = TagContainerEditor.readFacts(try mp4WithGenre("Pop"), container: .m4a)
        XCTAssertEqual(facts.genre, "Pop")
        XCTAssertEqual(GenreVocabulary.normalize([facts.genre ?? ""]), ["流行"])
    }

    func testMP4NumericGenreReads() throws {
        let facts = TagContainerEditor.readFacts(try mp4WithNumericGenre(18), container: .m4a)
        XCTAssertEqual(facts.genre, "17")
        XCTAssertEqual(GenreVocabulary.normalize([facts.genre ?? ""]), ["摇滚"])
    }

    func testLocalFileFactsDecodesOlderJSONWithoutGenre() throws {
        let legacy = """
        {"title":"晴天","artist":"周杰伦","hasCover":true,"unreadable":false}
        """
        let facts = try JSONDecoder().decode(LocalFileFacts.self, from: Data(legacy.utf8))
        XCTAssertEqual(facts.title, "晴天")
        XCTAssertNil(facts.genre)
        XCTAssertNil(facts.year)
        XCTAssertTrue(facts.hasCover)
    }

    func testYearReadsFromFLACID3AndMP4() throws {
        let flac = TagContainerEditor.readFacts(try flacWithGenreAndDate("Rock", "2003"),
                                                container: .flac)
        XCTAssertEqual(flac.year, 2003)
        XCTAssertEqual(GenreVocabulary.decadeName(for: flac.year ?? 0), "2000年代")
        let mp3 = TagContainerEditor.readFacts(try mp3WithGenreAndDate("Pop", "1998-05-01"),
                                               container: .mp3)
        XCTAssertEqual(mp3.year, 1998)
        let mp4 = TagContainerEditor.readFacts(try mp4WithGenreAndDate("Jazz", "2021-01-01T00:00:00Z"),
                                               container: .m4a)
        XCTAssertEqual(mp4.year, 2021)
        let noDate = TagContainerEditor.readFacts(try mp3WithGenre("Blues"), container: .mp3)
        XCTAssertNil(noDate.year)
    }
}

import Foundation

/// 容器解析器读出来的「文件里此刻有什么」（FR-LIB-004 文件是真相）。
///
/// 三个容器编辑器各自返回它，`TagContainerEditor.readFacts` 再映射成
/// `LocalFileFacts`；测试也直接拿它做逐字节断言（封面字节、时长）。
struct TagFileFields: Equatable, Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var lyrics: String?
    var genre: String?
    var year: Int?
    var cover: Data?
    var duration: TimeInterval?
    var unreadable: Bool

    init(title: String? = nil, artist: String? = nil, album: String? = nil,
         lyrics: String? = nil, genre: String? = nil, year: Int? = nil, cover: Data? = nil,
         duration: TimeInterval? = nil, unreadable: Bool = false) {
        self.title = title
        self.artist = artist
        self.album = album
        self.lyrics = lyrics
        self.genre = genre
        self.year = year
        self.cover = cover
        self.duration = duration
        self.unreadable = unreadable
    }
}

extension TagFieldSet {
    /// 有没有需要写进文件的字段：空值 = 不写该帧（保留文件原值）。
    var hasWritableTags: Bool {
        TagBytes.nullFree(title) != nil
            || TagBytes.nullFree(artist) != nil
            || TagBytes.nullFree(album) != nil
            || TagBytes.nullFree(lyrics) != nil
            || !(coverData?.isEmpty ?? true)
    }
}

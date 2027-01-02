import Foundation
import JZCore

func ms(_ s: Double) -> String { String(format: "%.2f ms", s * 1000) }

let titles = (0..<683).map { i in
    i % 7 == 0 ? "演示歌曲 \(i)" : (i % 5 == 0 ? "LilaS" : "Song Title \(i) 中文版")
}
let artists: [[String]] = (0..<683).map { i in
    i % 11 == 0 ? ["SawanoHiroyuki[nZk]", "たかはしほのか"] :
    (i % 3 == 0 ? ["周杰伦"] : (i % 4 == 0 ? ["Honoka Takahashi"] : ["歌手\(i)"]))
}
let albums = (0..<683).map { i in i % 9 == 0 ? "SawanoHiroyuki Billboard Live 2023" : "专辑 \(i)" }
var items: [DownloadItem] = []
let base = Date(timeIntervalSince1970: 1_700_000_000)
for i in 0..<683 {
    let track = DisplayedTrack(id: TrackID(platform: "qq", raw: "\(i)"),
                               title: titles[i], artists: artists[i], album: albums[i],
                               duration: TimeInterval(180 + i % 120), coverURL: nil, platform: .qq)
    items.append(DownloadItem(track: track, requestedQuality: .lossless,
                              status: .completed, createdAt: base.addingTimeInterval(Double(i))))
}

// current DownloadsScreen computes displayOrdered (via sortedVisibleItems) several times per body eval
let t0 = Date()
for _ in 0..<10 {
    var sink = 0
    for _ in 0..<6 {
        let visible = DownloadListQuery.visible(items, keyword: "", artist: nil)
        let ordered = DownloadListQuery.displayOrdered(visible)
        let paged = DownloadListPaging.page(ordered, limit: 80)
        sink += paged.count
    }
    _ = sink
}
print("6x displayOrdered(683) like one body eval:", ms(Date().timeIntervalSince(t0) / 10))

let t1 = Date()
for _ in 0..<10 {
    let visible = DownloadListQuery.visible(items, keyword: "", artist: nil)
    let ordered = DownloadListQuery.displayOrdered(visible)
    _ = DownloadListPaging.hasMore(ordered, limit: 80)
    _ = DownloadListPaging.page(ordered, limit: 80)
}
print("1x displayOrdered(683) + page/hasMore:", ms(Date().timeIntervalSince(t1) / 10))

let t2 = Date()
for _ in 0..<10 {
    let visible = DownloadListQuery.visible(items, keyword: "", artist: nil)
    _ = DownloadListQuery.groups(visible)
}
print("groups() alone (used inside displayOrdered + direct):", ms(Date().timeIntervalSince(t2) / 10))

// current FavoriteModel.isFavorite(track) replica
let favTitles = ["Avid", "LilaS", "晴天", "蓝莲花", "曾经的你", "你还想要我怎样"]
var favBucket: [String: [RecordingRef]] = [:]
for t in favTitles {
    let r = RecordingRef(title: t, artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"], album: "x", duration: 245)
    favBucket[IdentityEngine.identityKey(r), default: []].append(r)
}
let favIDs = Set((0..<21).map { "qq_\($0)" })

@MainActor func currentIsFavorite(_ track: DisplayedTrack) -> Bool {
    if favIDs.contains(track.id.key) { return true }
    let ref = track.recordingRef
    let key = IdentityEngine.identityKey(ref)
    return favBucket[key]?.contains { IdentityEngine.sameRecordingExactTitle($0, ref) } ?? false
}

@MainActor func fastIsFavorite(_ track: DisplayedTrack) -> Bool {
    if favIDs.contains(track.id.key) { return true }
    let key = IdentityEngine.identityKey(title: track.title)
    guard let bucket = favBucket[key], !bucket.isEmpty else { return false }
    let ref = track.recordingRef
    return bucket.contains { IdentityEngine.sameRecordingExactTitle($0, ref) }
}

@MainActor func fillLoop(_ check: @escaping (DisplayedTrack) -> Bool) -> Double {
    let t = Date()
    for _ in 0..<10 {
        var rows = 4
        while rows < 80 {
            rows += 4
            for i in 0..<rows { _ = check(items[i].track) }
        }
    }
    return Date().timeIntervalSince(t) / 10
}
print("fill loop 8->80 current isFavorite:", ms(fillLoop(currentIsFavorite)))
print("fill loop 8->80 fast isFavorite:", ms(fillLoop(fastIsFavorite)))

// T126 implementation: FavoriteIdentityIndex from JZCore (title-key bucket + memo)
let index = FavoriteIdentityIndex(refs: favTitles.map {
    RecordingRef(title: $0, artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"], album: "x", duration: 245)
})
@MainActor func indexIsFavorite(_ track: DisplayedTrack) -> Bool {
    if favIDs.contains(track.id.key) { return true }
    return index.matches(track)
}
print("fill loop 8->80 FavoriteIdentityIndex (with memo):", ms(fillLoop(indexIsFavorite)))


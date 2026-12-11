import Foundation

@MainActor
enum SongListPlay {

    @discardableResult
    static func play(_ list: [Song], tapped: Song, on player: PlayerEngine) -> Bool {
        guard let scope = QueueScope.pair(list, tapped: tapped) else { return false }
        player.play(queue: scope.songs, startAt: scope.index)
        return true
    }

    @discardableResult
    static func playAll(_ list: [Song], on player: PlayerEngine) -> Bool {
        guard !list.isEmpty else { return false }
        player.play(queue: list, startAt: 0)
        return true
    }
}

import Foundation
import Observation











@Observable
final class MyPlaylistStore {

    static let shared = MyPlaylistStore()


    private(set) var playlists: [ImportedPlaylist] = []

    private let fileURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("my_playlists.json")
    }()

    private init() {
        load()
    }



    var isEmpty: Bool { playlists.isEmpty }

    func playlist(id: String) -> ImportedPlaylist? {
        playlists.first { $0.id == id }
    }








    @MainActor
    @discardableResult
    func importLink(_ text: String) async throws -> ImportedPlaylist {
        guard let link = await PlaylistImport.resolve(text) else {
            throw PlaylistImportError.unrecognized
        }
        let playlist = try await PlaylistImport.fetch(link)
        add(playlist)
        return playlist
    }


    func add(_ playlist: ImportedPlaylist) {
        playlists = PlaylistImport.replacing(playlists, with: playlist)
        save()
    }




    func applySongMetadata(_ song: Song) {
        var changed = false
        for i in playlists.indices {
            guard let j = playlists[i].songs.firstIndex(where: { $0.id == song.id }) else { continue }
            let current = playlists[i].songs[j]
            guard current.name != song.name || current.singer != song.singer
                || current.album != song.album || current.picURL != song.picURL
                || current.meta != song.meta else { continue }
            var songs = playlists[i].songs
            songs[j] = song
            let p = playlists[i]
            playlists[i] = ImportedPlaylist(platform: p.platform, sourceID: p.sourceID,
                                            name: p.name, creator: p.creator, cover: p.cover,
                                            songs: songs, importedAt: p.importedAt)
            changed = true
        }
        if changed { save() }
    }

    func remove(_ id: String) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func removeAll() {
        playlists.removeAll()
        save()
    }



    private func save() {
        guard let data = try? JSONEncoder().encode(playlists) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([ImportedPlaylist].self, from: data) else {
            return
        }
        playlists = list
    }
}

import Foundation









final class IntentInbox: @unchecked Sendable {

    enum Request: Equatable {

        case playFavorites

        case startRecognition

        case search(String)
    }

    static let shared = IntentInbox()

    private let lock = NSLock()
    private var requests: [Request] = []

    init() {}

    func post(_ request: Request) {
        lock.lock()
        requests.append(request)
        lock.unlock()
    }


    func takeAll() -> [Request] {
        lock.lock()
        defer { lock.unlock() }
        let out = requests
        requests.removeAll()
        return out
    }

    var pendingCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return requests.count
    }
}





enum SongShare {

    static func text(song: Song) -> String {
        var lines: [String] = []
        let title = song.name.trimmingCharacters(in: .whitespaces)
        let singer = song.singer.trimmingCharacters(in: .whitespaces)
        lines.append(singer.isEmpty ? title : "\(title) - \(singer)")
        if !song.album.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.append("专辑：\(song.album)")
        }
        lines.append("来源：\(song.platform.displayName)")
        lines.append("— 来自 JZ 音乐")
        return lines.joined(separator: "\n")
    }

    static func text(song: Song?, source: StreamSource?) -> String {
        guard let song else { return "— 来自 JZ 音乐" }
        var text = text(song: song)
        if let source, !source.backendName.isEmpty, source.backendName != "本地文件" {
            text += "\n音源：\(source.backendName) · \(source.format.uppercased()) · \(source.kbps) kbps"
        }
        return text
    }
}

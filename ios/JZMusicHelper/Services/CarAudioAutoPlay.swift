import AVFoundation
import Foundation



















@MainActor
final class CarAudioAutoPlay {

    static let shared = CarAudioAutoPlay()

    private weak var player: PlayerEngine?
    private weak var feed: DiscoverFeed?
    private weak var library: LibraryStore?
    private var observer: NSObjectProtocol?

    private var starting = false

    private init() {}


    func attach(player: PlayerEngine, feed: DiscoverFeed, library: LibraryStore) {
        self.player = player
        self.feed = feed
        self.library = library
        guard observer == nil else { return }
        prepareSession()
        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in self?.handle(note) }
        }
    }


    private func prepareSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }



    private func handle(_ note: Notification) {
        guard SettingsStore.shared.carAutoPlay else { return }
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
              reason == .newDeviceAvailable else { return }
        let kind = Self.routeKind(AVAudioSession.sharedInstance().currentRoute.outputs.first)
        let playing = player?.isPlaying ?? false
        guard CarAudioRules.shouldAutoplay(enabled: true, isPlaying: playing, kind: kind) else {
            return
        }
        Task { await start() }
    }


    static func routeKind(_ port: AVAudioSessionPortDescription?) -> CarRouteKind {
        guard let type = port?.portType else { return .other }
        switch type {
        case .carAudio:
            return .carAudio
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
            return .bluetooth
        case .usbAudio:
            return .usb
        default:
            return .other
        }
    }



    private func start() async {
        guard let player else { return }
        guard !starting else { return }
        guard !player.isPlaying else { return }
        starting = true
        defer { starting = false }


        if player.hasCurrentSong {
            player.toggle()
            return
        }


        if let snapshot = PlaybackSnapshotStore.shared.load(), snapshot.canResume {
            player.play(queue: snapshot.effectiveQueue,
                        startAt: 0,
                        positionSeconds: snapshot.positionSec)
            library?.recordPlayed(snapshot.song)
            return
        }


        if let feed {
            await feed.loadHotIfNeeded()
        }
        let hot = feed?.hotSongs ?? []
        guard let first = hot.first else { return }
        player.play(queue: hot, startAt: 0)
        library?.recordPlayed(first)
    }
}

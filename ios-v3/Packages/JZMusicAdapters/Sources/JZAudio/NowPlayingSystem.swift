import Foundation
import JZCore
import JZDomain
#if canImport(MediaPlayer)
import MediaPlayer
#endif
#if canImport(UIKit)
import UIKit
#endif

#if canImport(MediaPlayer)

/// MediaPlayer 系统面薄适配：只负责写入与远程命令安装，业务状态不在这里。
final class NowPlayingSystem: @unchecked Sendable {
    private let lock = NSLock()
    private var remoteTargets: [(MPRemoteCommand, Any)] = []

    @MainActor func installRemoteHandlers(_ handler: @escaping @Sendable (NowPlayingCommand) -> Void) {
        let center = MPRemoteCommandCenter.shared()
        var targets: [(MPRemoteCommand, Any)] = []

        let fixed: [(MPRemoteCommand, NowPlayingCommand)] = [
            (center.playCommand, .play),
            (center.pauseCommand, .pause),
            (center.togglePlayPauseCommand, .toggle),
            (center.nextTrackCommand, .next),
            (center.previousTrackCommand, .previous),
        ]
        for (command, mapped) in fixed {
            command.isEnabled = true
            let target = command.addTarget { _ in
                handler(mapped)
                return .success
            }
            targets.append((command, target))
        }

        center.changePlaybackPositionCommand.isEnabled = true
        let seekTarget = center.changePlaybackPositionCommand.addTarget { event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            handler(.seek(positionEvent.positionTime))
            return .success
        }
        targets.append((center.changePlaybackPositionCommand, seekTarget))

        lock.lock()
        remoteTargets = targets
        lock.unlock()
    }

    @MainActor func removeRemoteHandlers() {
        lock.lock()
        let targets = remoteTargets
        remoteTargets = []
        lock.unlock()
        for entry in targets {
            entry.0.removeTarget(entry.1)
        }
    }

    @MainActor func apply(_ item: NowPlayingItem, artworkData: Data?) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.artist,
            MPMediaItemPropertyAlbumTitle: item.album,
            MPMediaItemPropertyPlaybackDuration: item.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: item.position,
            MPNowPlayingInfoPropertyPlaybackRate: item.isPlaying ? 1.0 : 0.0,
        ]
        if let artwork = Self.makeArtwork(artworkData) {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = item.isPlaying ? .playing : .paused
    }

    @MainActor func applyArtwork(_ data: Data) {
        guard let artwork = Self.makeArtwork(data) else { return }
        let center = MPNowPlayingInfoCenter.default()
        var info = center.nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyArtwork] = artwork
        center.nowPlayingInfo = info
    }

    @MainActor func clear() {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }

    private static func makeArtwork(_ data: Data?) -> MPMediaItemArtwork? {
        #if canImport(UIKit)
        guard let data, let image = UIImage(data: data) else { return nil }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        #else
        return nil
        #endif
    }
}

#else

/// 非 Apple 平台的占位实现（Linux 编译用）。
final class NowPlayingSystem: @unchecked Sendable {
    @MainActor func installRemoteHandlers(_ handler: @escaping @Sendable (NowPlayingCommand) -> Void) {
        _ = handler
    }

    @MainActor func removeRemoteHandlers() {}

    @MainActor func apply(_ item: NowPlayingItem, artworkData: Data?) {
        _ = item
        _ = artworkData
    }

    @MainActor func applyArtwork(_ data: Data) {
        _ = data
    }

    @MainActor func clear() {}
}

#endif

import Foundation
import JZCore
import JZDomain

public actor AudioPortLive: AudioPlayerPort {
    private var currentURL: URL?
    private var isPlaying = false

    public init() {}

    public func load(_ url: URL) async throws(AppFailure) {
        currentURL = url
        isPlaying = false
    }

    public func play() async {
        isPlaying = currentURL != nil
    }

    public func pause() async {
        isPlaying = false
    }

    public func stop() async {
        isPlaying = false
        currentURL = nil
    }
}

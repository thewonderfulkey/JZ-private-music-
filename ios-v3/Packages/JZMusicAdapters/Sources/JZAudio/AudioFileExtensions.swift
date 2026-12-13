import JZCore

/// 扩展名 → 容器：只认 AudioContainer 一张表，别处不再自己写一遍。
enum AudioFileExtensions {
    static func container(forExtension raw: String) -> AudioContainer? {
        let lowered = raw.lowercased()
        guard !lowered.isEmpty else { return nil }
        for container in AudioContainer.allCases where container != .unknown {
            if container.fileExtension == lowered { return container }
        }
        return nil
    }

    static func isPlayable(extension raw: String) -> Bool {
        guard let container = container(forExtension: raw) else { return false }
        return StreamPolicies.playableContainers.contains(container)
    }
}

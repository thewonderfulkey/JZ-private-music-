import Foundation

public enum LaunchStage: String, CaseIterable, Codable, Sendable {
    case launching
    case settingsLoaded
    case playbackStarted
    case libraryStarted
    case downloadsStarted
    case ready
}

public enum LaunchPolicies {
    public static let statePath = "Data/LaunchState.json"

    public static func displayText(for raw: String) -> String {
        switch LaunchStage(rawValue: raw) {
        case .launching: return "正在启动"
        case .settingsLoaded: return "设置已加载"
        case .playbackStarted: return "播放已启动"
        case .libraryStarted: return "收藏与最近播放已启动"
        case .downloadsStarted: return "下载已启动"
        case .ready: return "启动完成"
        case nil: return raw
        }
    }
}

import Foundation
import Observation
import JZCore
import JZDomain

@MainActor
@Observable
public final class PlaybackDiagnosticsModel {
    public private(set) var entries: [DiagnosticEntry] = []
    public private(set) var lastLaunch: LaunchState?
    public private(set) var copied = false

    private let reader: any DiagnosticsReading
    private let launchState: any LaunchStateReading
    private let clipboard: any ClipboardWriting

    public init(reader: any DiagnosticsReading,
                launchState: any LaunchStateReading,
                clipboard: any ClipboardWriting) {
        self.reader = reader
        self.launchState = launchState
        self.clipboard = clipboard
    }

    public var entryCount: Int { entries.count }

    public var lastLaunchText: String {
        guard let lastLaunch else { return "还没有上次启动记录" }
        let stage = LaunchPolicies.displayText(for: lastLaunch.stage)
        if lastLaunch.cleanExit {
            return "\(stage)（正常切后台）"
        }
        return "\(stage)（未正常退出，可能是闪退）"
    }

    public func refresh() async {
        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支
        lastLaunch = await launchState.lastLaunch()
    }

    public func copyAll() async {
        guard !entries.isEmpty else { return }
        let text = entries.map(Self.line).joined(separator: "\n")
        await clipboard.write(text)
        copied = true
    }

    public func resetCopied() {
        copied = false
    }

    public static func line(_ entry: DiagnosticEntry) -> String {
        "\(timeFormatter.string(from: entry.at)) [\(entry.level.rawValue)] \(entry.event)"
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

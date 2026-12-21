import Foundation
import UIKit
import JZCore
import JZDomain

/// 系统剪贴板唯一 live 类型：写 = 播放诊断「复制」（FR-SET-009）；读 = 歌单导入「从剪贴板粘贴」。
public struct PasteboardClipboardLive: ClipboardWriting, ClipboardReading {
    public init() {}

    public func write(_ text: String) async {
        await MainActor.run {
            UIPasteboard.general.string = text
        }
    }

    /// 只读文本；无文本/非文本返回 nil。
    public func readText() async -> String? {
        await MainActor.run {
            UIPasteboard.general.string
        }
    }
}

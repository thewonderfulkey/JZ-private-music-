import Foundation
import UIKit
import JZDomain

/// 播放诊断「复制」按钮（FR-SET-009）：写系统剪贴板只此一处。
public struct PasteboardClipboardLive: ClipboardWriting {
    public init() {}

    public func write(_ text: String) async {
        await MainActor.run {
            UIPasteboard.general.string = text
        }
    }
}

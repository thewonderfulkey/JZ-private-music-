import Foundation

/// 读系统剪贴板文本（歌单导入页「从剪贴板粘贴」唯一端口）。
///
/// 只读文本；无文本/非文本返回 nil。Features 不 import UIKit/Pasteboard（G02），
/// 生产实现是 JZPlatform 的 `PasteboardClipboardLive`（与写剪贴板同一个 live 类型）。
public protocol ClipboardReading: Sendable {
    func readText() async -> String?
}

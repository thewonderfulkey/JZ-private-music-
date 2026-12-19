import XCTest
@testable import JZCore

/// 下载完成通知文案：设置页开关标题/说明/被拒提示只从 JZCore 引用；不含 G15 禁用词。
final class DownloadNotificationCopyTests: XCTestCase {
    private let g15BannedWords = ["失败", "错误", "无法", "超时", "重试", "暂无", "网络", "请稍后", "不可用", "不能播放"]

    func testCopyIsExactAndTellsUserNextStep() {
        XCTAssertEqual(DownloadNotificationCopy.title, "下载完成通知")
        XCTAssertEqual(DownloadNotificationCopy.detail,
                       "打开后，下载完成时用系统通知提醒；关闭时只在 App 内显示。")
        XCTAssertEqual(DownloadNotificationCopy.permissionDenied,
                       "通知权限被关闭，请到系统设置 → JZ 音乐 里打开。")
        XCTAssertTrue(DownloadNotificationCopy.permissionDenied.contains("系统设置"),
                      "被拒提示必须引导去系统设置")
        XCTAssertTrue(DownloadNotificationCopy.detail.contains("只在 App 内显示"),
                      "说明必须写清关闭时只在 App 内显示")
    }

    func testCopyAvoidsG15BannedWords() {
        let entries: [(String, String)] = [
            ("title", DownloadNotificationCopy.title),
            ("detail", DownloadNotificationCopy.detail),
            ("permissionDenied", DownloadNotificationCopy.permissionDenied),
        ]
        for (name, text) in entries {
            XCTAssertFalse(text.isEmpty, "\(name) 文案为空")
            for word in g15BannedWords {
                XCTAssertFalse(text.contains(word),
                               "\(name) 含 G15 禁用词「\(word)」：\(text)")
            }
        }
    }
}

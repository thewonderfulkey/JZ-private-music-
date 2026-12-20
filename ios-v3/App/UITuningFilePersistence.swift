import Foundation
import JZUI

/// UI 调参文件持久化（只给测试包的 `UITuningStore` 用；FileManager 只在 App 组合根，视图层不碰——G02）。
///
/// 文件：`Documents/ui-tuning.json`（老板调完我可用 `tools/dev/device_download_files.py pull` 直读）。
/// 正式包（`JZ_UI_TUNING` 未定义）不会调用读/写；本文件仍编译但无副作用。
final class UITuningFilePersistence: UITuningPersisting {
    let fileURL: URL
    let appVersion: String
    let build: String

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        self.fileURL = documents.appendingPathComponent("ui-tuning.json")
        let info = Bundle.main.infoDictionary
        self.appVersion = info?["CFBundleShortVersionString"] as? String ?? "?"
        self.build = info?["CFBundleVersion"] as? String ?? "?"
    }

    func loadTuningData() -> Data? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return try? Data(contentsOf: fileURL)
    }

    @discardableResult
    func saveTuningData(_ data: Data) -> Bool {
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

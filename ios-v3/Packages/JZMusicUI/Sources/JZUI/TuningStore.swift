import Foundation
import Observation
import SwiftUI
import JZCore

/// 调参文件持久化端口（`Documents/ui-tuning.json` 由 App 组合根实现；视图层不碰 FileManager——G02）。
public protocol UITuningPersisting: AnyObject {
    func loadTuningData() -> Data?
    @discardableResult
    func saveTuningData(_ data: Data) -> Bool
}

private struct UITuningEnvironmentKey: EnvironmentKey {
    static let defaultValue: UITuningStore? = nil
}

public extension EnvironmentValues {
    /// UI 调参存储（测试包注入；未注入时各组件回落到 `VisualTuningValues.default`）。
    var uiTuning: UITuningStore? {
        get { self[UITuningEnvironmentKey.self] }
        set { self[UITuningEnvironmentKey.self] = newValue }
    }
}

public extension View {
    func uiTuning(_ store: UITuningStore?) -> some View {
        environment(\.uiTuning, store)
    }
}

/// UI 调参唯一状态源（老板拍板 P14-A / 调参界面方案 A）：
/// - 测试包编译（`JZ_UI_TUNING`）时：启动读 `Documents/ui-tuning.json`；改动防抖 0.35s 自动写回；`saveNow()` 立即写；
/// - 正式包（未定义 `JZ_UI_TUNING`）：永不读/写文件、入口不编译；`values` 恒为默认（旧版实际参数）。
/// 值本身是 `JZCore.VisualTuningValues`（纯数据 + 测试）；这里只管状态、读盘/落盘与导出。
@MainActor
@Observable
public final class UITuningStore {
    public var values: VisualTuningValues
    public private(set) var isTuning = false
    public private(set) var lastSavedAt: Date?
    public private(set) var saveMessage: String?
    public private(set) var saveFailed = false

    private let persistence: UITuningPersisting?
    private let appVersion: String
    private let build: String

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    public static var isEnabled: Bool {
        #if JZ_UI_TUNING
        return true
        #else
        return false
        #endif
    }

    public init(persistence: UITuningPersisting? = nil,
                appVersion: String = "",
                build: String = "") {
        self.persistence = persistence
        self.appVersion = appVersion
        self.build = build
        self.values = .default
        loadIfNeeded()
    }

    public func setTuning(_ enabled: Bool) {
        isTuning = enabled
    }

    /// 每次改动后由调参界面调用：0.35s 防抖写回本机（拖滑块时不会每帧写盘）。
    public func scheduleSave() {
        #if JZ_UI_TUNING
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
        #endif
    }

    /// 立即写 `ui-tuning.json`（老板点「保存/完成」或自动保存防线）。
    public func saveNow() {
        #if JZ_UI_TUNING
        saveTask?.cancel()
        saveTask = nil
        let now = Date()
        guard let data = VisualTuningCodec.encode(values,
                                                  appVersion: appVersion,
                                                  build: build,
                                                  savedAt: now) else {
            saveFailed = true
            saveMessage = FailureCopy.tuningEncodeFailed
            return
        }
        let ok = persistence?.saveTuningData(data) ?? false
        saveFailed = !ok
        if ok {
            lastSavedAt = now
            saveMessage = FailureCopy.tuningSaved(Self.timeText(now))
        } else {
            saveMessage = FailureCopy.tuningSaveFailed
        }
        #endif
    }

    public func resetAll() {
        values = .default
        saveNow()
    }

    public func resetPlayer() {
        values.player = PlayerVisualTuning()
        saveNow()
    }

    public func resetLyrics() {
        values.lyrics = LyricVisualTuning()
        saveNow()
    }

    public func resetChrome() {
        values.chrome = ChromeVisualTuning()
        saveNow()
    }

    /// 导出给老板复制/分享、或我落码时对照的 JSON 文本。
    public func exportJSON() -> String {
        guard let data = VisualTuningCodec.encode(values,
                                                  appVersion: appVersion,
                                                  build: build,
                                                  savedAt: Date()),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    private func loadIfNeeded() {
        #if JZ_UI_TUNING
        #if DEBUG
        // UI 用例测试缝：`JZ_TUNING_RESET=1` 本次启动忽略旧文件、从默认值开始（不删文件；改完保存才覆盖）。
        if ProcessInfo.processInfo.environment["JZ_TUNING_RESET"] == "1" {
            return
        }
        #endif
        guard let data = persistence?.loadTuningData(),
              let loaded = VisualTuningCodec.decode(data) else {
            return
        }
        values = loaded
        #endif
    }

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

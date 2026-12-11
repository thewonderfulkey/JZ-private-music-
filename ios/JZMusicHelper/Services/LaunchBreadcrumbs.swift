import Foundation























enum LaunchBreadcrumbs {



    private static let stageKey = "launch.lastStage"
    private static let timeKey = "launch.lastStageAt"
    private static let cleanKey = "launch.lastExitClean"


    @MainActor
    static func mark(_ stage: String) {
        let d = UserDefaults.standard
        d.set(stage, forKey: stageKey)
        d.set(Date().timeIntervalSince1970, forKey: timeKey)
        PlaybackTrace.shared.log("启动:\(stage)")
    }


    static func markCleanExit() {
        UserDefaults.standard.set(true, forKey: cleanKey)
    }


    static func markForeground() {
        UserDefaults.standard.set(false, forKey: cleanKey)
    }



    private static let lock = NSLock()

    private static var pageName = "启动"

    private static var facts: [String: String] = [:]

    private static var snapshotStarted = false

    private static let writeQueue = DispatchQueue(label: "com.jz.diagnostics.breadcrumb", qos: .utility)






    static func markPage(_ name: String) {
        lock.lock()
        pageName = name
        lock.unlock()
        event("页面", "进入 \(name)")
    }

    static func setFact(_ key: String, _ value: String) {
        lock.lock()
        facts[key] = value
        lock.unlock()
    }



    static func event(_ area: String, _ detail: String) {
        let line = "\(CrashReporter.stamp()) · \(area) · \(detail)\n"
        guard let data = line.data(using: .utf8) else { return }
        writeQueue.async {
            CrashReporter.appendData(data, to: "ui.log",
                                     in: CrashReporter.directory(), rotateAfter: 300_000)
        }
    }


    private static func snapshotParts() -> String {
        lock.lock()
        let page = pageName
        let snapshot = facts
        lock.unlock()


        var parts = ["页面=\(page)"]
        for key in ["列表", "来源", "翻页"] {
            if let value = snapshot[key] { parts.append("\(key)=\(value)") }
        }

        parts.append("解码=\(DecodeGauge.shared.text)")
        for key in snapshot.keys.sorted() where !["列表", "来源", "翻页"].contains(key) {
            parts.append("\(key)=\(snapshot[key] ?? "")")
        }
        return parts.joined(separator: " · ")
    }


    private static func snapshotLine(_ parts: String) -> String {
        "\(CrashReporter.stamp()) · " + parts
            + " · 内存=\(String(format: "%.0f", CrashReporter.residentMB()))MB\n"
    }






    @MainActor
    static func startSnapshot() {
        guard !snapshotStarted else { return }
        snapshotStarted = true
        Task { @MainActor in
            var lastParts = ""
            var lastWriteAt = Date.distantPast
            while !Task.isCancelled {
                let parts = snapshotParts()
                let now = Date()
                if parts != lastParts || now.timeIntervalSince(lastWriteAt) >= 60 {
                    lastParts = parts
                    lastWriteAt = now
                    let line = snapshotLine(parts)
                    writeQueue.async {
                        CrashReporter.overwrite(line, to: "state.log", in: CrashReporter.directory())
                    }
                }
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    break
                }
            }
        }
    }




    @MainActor
    static func reportLastRun() {
        let d = UserDefaults.standard
        let stage = d.string(forKey: stageKey)
        let clean = d.bool(forKey: cleanKey)

        if let stage, !stage.isEmpty {
            let ts = d.double(forKey: timeKey)
            let when = ts > 0
                ? DateFormatter.localizedString(from: Date(timeIntervalSince1970: ts),
                                                dateStyle: .none, timeStyle: .medium)
                : "—"
            let verdict = clean ? "上次正常退到后台" : "上次**没有**正常退到后台（可能是闪退/被杀）"
            PlaybackTrace.shared.log("上次运行", "最后阶段=\(stage) @\(when) · \(verdict)")
        }


        if let last = CrashReporter.tailLines("state.log", count: 1).first {
            PlaybackTrace.shared.log("上次现场", last.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let actions = CrashReporter.tailLines("ui.log", count: 6)
        if !actions.isEmpty {
            PlaybackTrace.shared.log("上次动作", "以下 \(actions.count) 条为死前最后动作")
            for line in actions {
                PlaybackTrace.shared.log("上次动作", line.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }


        startSnapshot()
    }
}

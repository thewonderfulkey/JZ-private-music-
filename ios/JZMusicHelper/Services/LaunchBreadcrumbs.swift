import Foundation

// MARK: - 启动阶段面包屑 + 崩溃取证状态机（2026-11-27 建 / 2026-12-07 重做）
//
// 目的：闪退时**没有栈**也要知道"崩在哪个页面、列表多大、几个解码在跑"。
//
// 2026-12-07 那次事故暴露了旧实现的两个硬伤，这里一起修掉：
//   ① **顺序反了**：`SplashView` 原来先 `mark("splash-start")` 再 `reportLastRun()`，
//      于是 reportLastRun 读到的是**本次刚写的那条**——两次崩溃都显示
//      `最后阶段=splash-start @本次启动时间`，这条证据等于没有。
//   ② **只有"阶段"没有"现场"**：阶段只覆盖启动流程，用户用着用着崩时，
//      最后一次阶段还停在 `discover-load-done`，看不出他在哪一屏、在做什么。
//
// 现在分三层：
//   · `trace.log`  —— 播放/网络事件（原有，不动）
//   · `ui.log`     —— 行为面包屑：页面进出、列表翻页、封面解码兜底（**追加**，300KB 环形）
//   · `state.log`  —— **每秒覆盖写**的现场快照（单行）。SIGKILL 来不及写任何东西，
//                     能拿到的"最后一秒"就只能靠它。
//
// 下次启动时 `reportLastRun()` 会把上一次的 `state.log` 尾行 + `ui.log` 尾几行
// 抄进 `trace.log` 开头——老板发来的诊断包里第一段就能看到死前在干嘛。
//
// 只做记录，不改任何行为；开销是每秒一次几十字节的覆盖写。

enum LaunchBreadcrumbs {

    // MARK: - 上一次运行（阶段）

    private static let stageKey = "launch.lastStage"
    private static let timeKey = "launch.lastStageAt"
    private static let cleanKey = "launch.lastExitClean"

    /// 记一个启动阶段
    @MainActor
    static func mark(_ stage: String) {
        let d = UserDefaults.standard
        d.set(stage, forKey: stageKey)
        d.set(Date().timeIntervalSince1970, forKey: timeKey)
        PlaybackTrace.shared.log("启动:\(stage)")
    }

    /// App 进入后台 = 这一次运行基本正常（闪退不会走这里）
    static func markCleanExit() {
        UserDefaults.standard.set(true, forKey: cleanKey)
    }

    /// 回到前台：清掉"干净退出"标记，下一次启动才能区分"上次是切后台还是崩了"
    static func markForeground() {
        UserDefaults.standard.set(false, forKey: cleanKey)
    }

    // MARK: - 现场（页面 / 事实 / 快照）

    private static let lock = NSLock()
    /// 当前页面（各页 `.onAppear` 里写）
    private static var pageName = "启动"
    /// 当前页面的事实（列表条数、来源、解码闸水位…），快照里拼成 `k=v` 串
    private static var facts: [String: String] = [:]
    /// 快照循环是否已经起来
    private static var snapshotStarted = false
    /// 事件落盘队列（串行，避开主线程 IO）
    private static let writeQueue = DispatchQueue(label: "com.jz.diagnostics.breadcrumb", qos: .utility)

    /// 切换当前页面（各页 `.onAppear` / `.task` 里写）。
    ///
    /// **不加 `@MainActor`**：SwiftUI 的 `.task` 是 `@Sendable` 闭包，
    /// 在里面调 `@MainActor` 同步函数必须 `await`；这几个只是加锁改两个静态变量，
    /// 让任何线程都能直接写，调用点更干净。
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

    /// 行为面包屑：**任何线程都能调**（解码在后台线程，不该为了记一行日志切主线程）。
    /// 只做一次串行队列的追加写，不碰 UI、不改状态。
    static func event(_ area: String, _ detail: String) {
        let line = "\(CrashReporter.stamp()) · \(area) · \(detail)\n"
        guard let data = line.data(using: .utf8) else { return }
        writeQueue.async {
            CrashReporter.appendData(data, to: "ui.log",
                                     in: CrashReporter.directory(), rotateAfter: 300_000)
        }
    }

    /// 拼一行现场快照
    private static func snapshotLine() -> String {
        lock.lock()
        let page = pageName
        let snapshot = facts
        lock.unlock()

        // 固定顺序，方便肉眼对比两天的日志
        var parts = ["页面=\(page)"]
        for key in ["列表", "来源", "翻页"] {
            if let value = snapshot[key] { parts.append("\(key)=\(value)") }
        }
        // 解码闸水位直接从闸门读：它和封面链路同频，比"每秒上报一次"准
        parts.append("解码=\(DecodeGauge.shared.text)")
        for key in snapshot.keys.sorted() where !["列表", "来源", "翻页"].contains(key) {
            parts.append("\(key)=\(snapshot[key] ?? "")")
        }
        parts.append("内存=\(String(format: "%.0f", CrashReporter.residentMB()))MB")
        return "\(CrashReporter.stamp()) · " + parts.joined(separator: " · ") + "\n"
    }

    /// 起一个每秒覆盖写的快照循环（只启动一次）。
    ///
    /// 为什么是**覆盖**而不是追加：SIGKILL 不会给 App 收尾的机会，
    /// 唯一能留下的就是"最后一秒盘上有什么"。覆盖写保证文件永远只有一行、永远是最近的现场，
    /// 而且不会把用户几个月的日志撑到几十 MB。
    @MainActor
    static func startSnapshot() {
        guard !snapshotStarted else { return }
        snapshotStarted = true
        Task { @MainActor in
            // 用 `catch break` 而不是 `try?`：`try?` 会把取消异常吞掉，
            // 循环立刻转下一圈 → 主线程 100% 空转（比不记录还糟）。
            while !Task.isCancelled {
                let line = snapshotLine()
                writeQueue.async {
                    CrashReporter.overwrite(line, to: "state.log", in: CrashReporter.directory())
                }
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    break
                }
            }
        }
    }

    // MARK: - 上一次运行的收尾报告

    /// 上一次运行的收尾报告（**必须在 `mark("splash-start")` 之前调用**）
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

        // 死前最后一秒的现场：SIGKILL 时这是唯一证据
        if let last = CrashReporter.tailLines("state.log", count: 1).first {
            PlaybackTrace.shared.log("上次现场", last.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // 死前最后几个动作（页面进出 / 翻页 / 解码兜底）
        let actions = CrashReporter.tailLines("ui.log", count: 6)
        if !actions.isEmpty {
            PlaybackTrace.shared.log("上次动作", "以下 \(actions.count) 条为死前最后动作")
            for line in actions {
                PlaybackTrace.shared.log("上次动作", line.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        // 报告写完再起快照，避免把自己刚写的覆盖上去
        startSnapshot()
    }
}

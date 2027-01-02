#!/usr/bin/env python3
"""G28 的考试：系统面单一源（R1–R6）违规写法必须红；合规写法/注释/字符串/越界/逃逸必须绿；缺文件/坏配置不静默绿。

红样本（逐条对应闸的六组规则）：
  R1 Intents 只经 Inbox：perform 内 `PlayerModel`+`URLSession`；其余 9 个禁词；Intent 文件多 import；
      `openAppWhenRun = false` / 缺 `openAppWhenRun` / 计算属性 `{ false }` / 类型体外 `= false`；
      未知 `ExtraIntent: AppIntent`；缺 `SearchMusicIntent`；缺 `perform`；post case 不匹配；perform 不 post；
      `: AppIntent` 放在文件名不含 Intent 的文件；
  R2 Inbox 唯一：第二 `SecondInbox` 类型；`actor IntentInbox` 出 IntentInbox.swift；`IntentInbox.shared`
      出 5 文件（Features 文件）；`takeAll(` 出 5 文件（双报）；AppIntentRouter `post(`（含别名 `box.post`）；
      `IntentInbox.shared.post` 出 5 文件（双报）；`IntentInbox()` 构造（AppEntry 1 / JZCore 其它文件 2）；
      `shared` 理由不含「唯一持有者」/ 裸 `// singleton-ok` / 标记写上一行；AppDelegate 投错 case /
      缺 `.openDownloads` 投递；AppIntentRouter 缺 `takeAll(`；JZIntents/JZCore 里第二 `JZInbox`；
  R3 Widget 单池只依赖 JZCore：Widget 多 import（Foundation/JZUI）；`URLSession`/`FileManager`/`UserDefaults`；
      Widget 里 `group.com.jz`；Widget 里 `UserDefaults(suiteName: "group.com.jz...")`（R3 2 + R4 1 = 3）；
      `DiscoverCatalog`/`hotSeedWords`；Widget 内 `WidgetSong(`；App 里 `WidgetSong(`；JZCore 里
      `WidgetSongGroup(`；App 里 `WidgetPolicies.groups`；Widget 缺 `AppLinkPolicy`；Widget 缺
      `WidgetPolicies`+`picks`（2）；Widget 主文件缺失；Widget 写死池内歌名（2）；Widget 字符串数组 /
      二字符串元组；非 demo 非 Widget 文件 5 个池内歌名（复制池）；pbxproj Widget target 多依赖
      `JZUI` / 缺 `JZCore`（2）/ 缺 `packageProductDependencies` / 缺 Widget target；WidgetPolicies 无池；
  R4 无 App Group：entitlements 里 `com.apple.security.application-groups` + `group.com.jz`（2）；
      App Info.plist 里 `group.com.jz`；Widget Info.plist 里 `group.com.jz`；pbxproj 里 `group.com.jz`；
      `UserDefaults(suiteName: "com.example.shared")`；非 Widget 的 App 里 `group.com.jz`/`application-groups`/
      `forSecurityApplicationGroupIdentifier`（4）；entitlements 带 `gate-g28-ok` 仍红（配置不可逃逸）；
  R5 scheme 单一源：Info.plist `jzmusic2`；多 scheme；缺 `CFBundleURLTypes`；`CFBundleURLSchemes` 形状错；
      坏 plist；只在注释里写 `CFBundleURLSchemes jzmusic`（证明用 plistlib 而非正则）；AppLink
      `scheme = "jzmusic2"`；缺 scheme；缺 `AppLinkPolicy`；非 AppLink 文件 `jzmusic://`；`onOpenURL`
      在 JZMusicApp；`RootShellView` 两处 `onOpenURL`；`RootShellView` 缺 `onOpenURL`；
  R6 Car 规则复用：Domain 里 `CarAudioRules`+`extension CarAudioAction`（2）；CarAudioPolicies 缺
      `CarAudioAction`；无 `PlaybackMemoryRules.isRestorable(` 且写 `>= 3`/`>= 8`（3）；CarAudioCoordinator
      写 `>= 3`/`< 8`（2）；Domain 里第二 `CarAudioCoordinator`；Features 构造 `CarAudioCoordinator(`；
      协调器不调 `CarAudioRules.action(`；JZAudio 第二 `CarAudioRouteMonitorLive`；Features 构造监听；
      Observer 缺 `CarAudioRouteMonitorLive`；App 缺 `CarAudioCoordinator(` / 缺监听构造；协调器碰
      `AVAudioSession`；Features 文件碰 `AVAudioSession`。
逃逸样本（G28）：同行带理由绿：R1（PlayerModel）、R2（IntentInbox 引用）、R3（Widget 数组/import）、
  R4（App 字符串 group）、R5（`jzmusic://` 字面量 / `onOpenURL`）、R6（AVAudioSession）；无效形态仍红：
  裸标记、上一行、块注释、字符串里的同形标记、其它闸标记、仅放行同一行（第二处仍红）、配置类/缺文件
  不可逃逸。
绿样本：完整契约形态（3 Intent 只 post + openAppWhenRun 三种写法 + Foundation trim；Inbox singleton
  带理由；Widget 只 import 三件 + picks/groupTitle/nextRefresh/widgetURL；AppContainer DemoMode 3 首
  池内歌名 + DemoDownload 6 首池内歌名（demo 放行）；非 demo 文件 4 首池内歌名（<5 放行）；
  Info.plist plistlib 解析；AppLink 含 `jzmusic://` 说明串；CarAudioPolicies 注释里的 `>= 3`/`>= 8`/
  AVAudioSession 不算；Feature 注释里的 IntentInbox/onOpenURL；App 注释里的 AVAudioSession/group.com.jz；
  UITests/Tests/.build entitlements 越界；`GreenPlistNotRegex`（注释/额外 key 里的 `CFBundleURLSchemes`
  不误判）；整树。
另验：缺 10 个 Swift 锚点逐个红（每个 1 条、报在期望路径第 1 行）；缺 Widget 主文件红；ios-v3 存在但
  缺 App Info.plist / Widget Info.plist / project.pbxproj → exit 2（不静默绿）；空仓库/无 ios-v3 绿；
  根不存在 exit 2；有 ios-v3 但无 Swift 锚点 → exit 1 且报缺文件（不静默绿）。

用法：python tools/gates/g28_system_single_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g28_system_single_source.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"

INTENTS_FILE = "ios-v3/App/JZIntents.swift"
INBOX_FILE = f"{CORE}/IntentInbox.swift"
APPLINK_FILE = f"{CORE}/AppLink.swift"
WIDGET_POLICIES_FILE = f"{CORE_POLICIES}/WidgetPolicies.swift"
CAR_POLICIES_FILE = f"{CORE_POLICIES}/CarAudioPolicies.swift"
CAR_COORDINATOR_FILE = f"{DOMAIN}/Audio/CarAudioCoordinator.swift"
ROUTER_FILE = f"{FEATURES}/Shell/AppIntentRouter.swift"
ROOTSHELL_FILE = f"{FEATURES}/Shell/RootShellView.swift"
WIDGET_MAIN_FILE = "ios-v3/Widget/JZWidgets.swift"
APP_DELEGATE_FILE = "ios-v3/App/AppDelegate.swift"
APP_ENTRY_FILE = "ios-v3/App/JZMusicApp.swift"
APP_CONTAINER_FILE = "ios-v3/App/AppContainer.swift"
AUDIO_SESSION_LIVE_FILE = f"{AUDIO}/AudioSessionLive.swift"
AUDIO_OBSERVER_FILE = f"{AUDIO}/AudioSessionObserver.swift"
APP_INFO_PLIST = "ios-v3/App/Resources/Info.plist"
WIDGET_INFO_PLIST = "ios-v3/Widget/Info.plist"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
ENTITLEMENTS = "ios-v3/App/JZMusic.entitlements"
UITESTS = "ios-v3/UITests/SystemSurfaceUITests.swift"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/SystemProbeTests.swift"

# ---------------------------------------------------------------------------
# 绿样本（真实契约形态）
# ---------------------------------------------------------------------------

GREEN_INFO_PLIST = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleDisplayName</key>
\t<string>JZ 音乐</string>
\t<key>CFBundleURLTypes</key>
\t<array>
\t\t<dict>
\t\t\t<key>CFBundleURLName</key>
\t\t\t<string>com.jz.musichelper.deeplink</string>
\t\t\t<key>CFBundleURLSchemes</key>
\t\t\t<array>
\t\t\t\t<string>jzmusic</string>
\t\t\t</array>
\t\t</dict>
\t</array>
</dict>
</plist>
"""

GREEN_WIDGET_INFO_PLIST = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleDisplayName</key>
\t<string>JZ 音乐 Widget</string>
\t<key>NSExtension</key>
\t<dict>
\t\t<key>NSExtensionPointIdentifier</key>
\t\t<string>com.apple.widgetkit-extension</string>
\t</dict>
</dict>
</plist>
"""

GREEN_ENTITLEMENTS = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>aps-environment</key>
\t<string>development</string>
</dict>
</plist>
"""


def _pbxproj(widget_deps=("JZCore",), include_widget: bool = True,
             include_widget_deps: bool = True) -> str:
    lines = ["// !$*UTF8*$!", "{", "\tobjects = {", "/* Begin PBXNativeTarget section */"]
    lines += [
        "\t\tAA0000000000000000000040 /* JZMusicHelper */ = {",
        "\t\t\tisa = PBXNativeTarget;",
        "\t\t\tname = JZMusicHelper;",
        "\t\t\tpackageProductDependencies = (",
        "\t\t\t\tAA0000000000000000000082 /* JZCore */,",
        "\t\t\t\tAA0000000000000000000083 /* JZUI */,",
        "\t\t\t);",
        "\t\t};",
    ]
    if include_widget:
        lines += [
            "\t\tAA0000000000000000000041 /* JZWidgets */ = {",
            "\t\t\tisa = PBXNativeTarget;",
            "\t\t\tname = JZWidgets;",
        ]
        if include_widget_deps:
            lines.append("\t\t\tpackageProductDependencies = (")
            for index, dep in enumerate(widget_deps):
                lines.append(f"\t\t\t\tAA000000000000000000008{index + 2} /* {dep} */,")
            lines.append("\t\t\t);")
        lines.append("\t\t};")
    lines += ["/* End PBXNativeTarget section */", "\t};", "}"]
    return "\n".join(lines) + "\n"


GREEN_PBXPROJ = _pbxproj()

GREEN_INTENTS = """import AppIntents
import Foundation
import JZCore

/// 绿样本：7 个 Intent 只把请求投进 IntentInbox。
/// T131：重试（灵动岛后台动作）与取消是 openAppWhenRun=false + 后台协议 + postAndWaitForHandling。
/// 注释里出现 PlayerModel / UserDefaults / UIApplication 不算（去注释去字符串后判）。
struct PlayFavoritesIntent: AppIntent {
    static var title: LocalizedStringResource = "播放我的收藏"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.playFavorites)
        return .result()
    }
}

struct StartRecognitionIntent: AppIntent {
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.startRecognition)
        return .result()
    }
}

struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.postAndWaitForHandling(.retryRecognition)
        return .result()
    }
}

struct CancelRecognitionIntent: AppIntent, LiveActivityIntent {
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.postAndWaitForHandling(.cancelRecognition)
        return .result()
    }
}

struct PlayRecognizedIntent: AppIntent {
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.playRecognized)
        return .result()
    }
}

struct ToggleRecognizedFavoriteIntent: AppIntent {
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.toggleRecognizedFavorite)
        return .result()
    }
}

struct SearchMusicIntent: AppIntent {
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "关键词")
    var keyword: String

    init() {}

    init(keyword: String) {
        self.keyword = keyword
    }

    func perform() async throws -> some IntentResult {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .result() }
        await IntentInbox.shared.post(.search(trimmed))
        return .result()
    }
}
"""

GREEN_INBOX = """import Foundation

public enum AppIntentRequest: Equatable, Sendable {
    case playFavorites
    case startRecognition
    case retryRecognition
    case cancelRecognition
    case playRecognized
    case toggleRecognizedFavorite
    case search(String)
    case openDownloads
}

/// 绿样本：唯一 Inbox（注释里提 IntentInbox 不算）。
public actor IntentInbox {
    public static let shared = IntentInbox() // singleton-ok 唯一持有者=App 进程：AppIntent 与 SwiftUI 只能通过它交接

    private var pending: [AppIntentRequest] = []

    public init() {}

    public func post(_ request: AppIntentRequest) {
        pending.append(request)
    }

    public func takeAll() -> [AppIntentRequest] {
        let taken = pending
        pending.removeAll()
        return taken
    }

    public func wakeups() -> AsyncStream<Void> {
        AsyncStream { _ in }
    }
}
"""

GREEN_APPLINK = """import Foundation

/// 绿样本：scheme 与深链唯一源（本文件允许 jzmusic:// 字面量/说明；注释不算违规）。
public enum AppLinkPolicy {
    public static let scheme: String = "jzmusic"
    public static let unknownNotice = "这个链接没有对应页面，已回到发现页"
    public static let docs = "jzmusic://discover"

    public static var widgetURL: URL? { url(for: .discover) }

    public static func url(for route: AppLinkRoute) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "discover"
        return components.url
    }

    public static func parse(_ url: URL) -> AppLinkRequest? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        return AppLinkRequest(route: .discover, isKnown: true)
    }
}
"""

GREEN_WIDGET_POLICIES = """import Foundation

public struct WidgetSong: Equatable, Hashable, Sendable {
    public let title: String
    public let artist: String

    public init(title: String, artist: String) {
        self.title = title
        self.artist = artist
    }
}

public struct WidgetSongGroup: Equatable, Sendable {
    public let title: String
    public let songs: [WidgetSong]

    public init(title: String, songs: [WidgetSong]) {
        self.title = title
        self.songs = songs
    }
}

/// 绿样本：静态池只在 JZCore/Policies/WidgetPolicies.swift（4 组 × 6 首；本样本给 6 首）。
public enum WidgetPolicies {
    public static let dailyCount = 3
    public static let groups: [WidgetSongGroup] = [
        WidgetSongGroup(title: "华语经典", songs: [
            WidgetSong(title: "晴天", artist: "周杰伦"),
            WidgetSong(title: "七里香", artist: "周杰伦"),
            WidgetSong(title: "青花瓷", artist: "周杰伦"),
            WidgetSong(title: "稻香", artist: "周杰伦"),
            WidgetSong(title: "演员", artist: "薛之谦"),
            WidgetSong(title: "后来", artist: "刘若英"),
        ]),
    ]

    public static func picks(for date: Date, calendar: Calendar = .current) -> [WidgetSong] {
        Array(groups[0].songs.prefix(dailyCount))
    }

    public static func groupTitle(for date: Date, calendar: Calendar = .current) -> String {
        groups[0].title
    }

    public static func nextRefresh(after date: Date, calendar: Calendar = .current) -> Date {
        date
    }
}
"""

GREEN_CAR_POLICIES = """import Foundation

/// 绿样本：车机纯规则；注释里的旧实现 `position >= 3` / `>= 8` 与 AVAudioSession 不算（去注释后判）。
public enum CarAudioAction: Equatable, Sendable {
    case none
    case playCurrent
    case restore(PlaybackSnapshot)
    case playHot
}

public enum CarAudioRules {
    public static func action(enabled: Bool, phase: PlaybackPhase, hasCurrentTrack: Bool,
                              route: AudioRoute, snapshot: PlaybackSnapshot?) -> CarAudioAction {
        guard enabled, route.isCarLike else { return .none }
        guard !phase.isActive else { return .none }
        if hasCurrentTrack { return .playCurrent }
        if let snapshot, canRestore(snapshot) { return .restore(snapshot) }
        return .playHot
    }

    public static func canRestore(_ snapshot: PlaybackSnapshot) -> Bool {
        PlaybackMemoryRules.isRestorable(snapshot)
    }
}
"""

GREEN_CAR_COORDINATOR = """import Foundation
import JZCore

/// 绿样本：车机协调器只走 CarAudioRules.action；注释里提 AVAudioSession / CarAudioRouteMonitorLive 不算。
public actor CarAudioCoordinator {
    private let routes: any CarRouteObserving
    private let playback: any PlaybackControlling

    public init(routes: any CarRouteObserving, playback: any PlaybackControlling) {
        self.routes = routes
        self.playback = playback
    }

    public func start() async {}

    public func handle(route: AudioRoute) async {
        let action = CarAudioRules.action(enabled: true, phase: .idle,
                                          hasCurrentTrack: false, route: route,
                                          snapshot: nil)
        switch action {
        case .none:
            break
        case .playCurrent:
            await playback.send(.command(.play))
        case .restore(let snapshot):
            await playback.send(.restore(snapshot))
        case .playHot:
            break
        }
    }
}
"""

GREEN_ROUTER = """import Foundation
import JZCore

/// 绿样本：AppIntentRouter 只 takeAll / wakeups，不 post（注释里提 post/IntentInbox 不算）。
@MainActor
final class AppIntentRouter {
    func wakeups() async -> AsyncStream<Void> {
        await IntentInbox.shared.wakeups()
    }

    func drain() async {
        let requests = await IntentInbox.shared.takeAll()
        for request in requests {
            await route(request)
        }
    }

    func route(_ request: AppIntentRequest) async {}
}
"""

GREEN_ROOTSHELL = """import SwiftUI
import JZFeatures

/// 绿样本：onOpenURL 只挂 RootShellView 一处；注释里提 onOpenURL / IntentInbox 不算。
struct RootShellView: View {
    private let intentRouter: AppIntentRouter

    var body: some View {
        Text("root")
            .onOpenURL { url in
                Task { await intentRouter.handle(url) }
            }
    }
}
"""

GREEN_WIDGET = """import SwiftUI
import WidgetKit
import JZCore

/// 绿样本：Widget 只 import 三件；读 WidgetPolicies.picks + AppLinkPolicy.widgetURL。
/// 注释里的 jzmusic://discover、UserDefaults(suiteName:) / group.com.jz / URLSession 不算。
private struct JZWidgetEntry: TimelineEntry {
    let date: Date
    let title: String
    let songs: [WidgetSong]
}

struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JZMusicWidget()
    }
}

struct JZMusicWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JZMusicWidget", provider: JZWidgetProvider()) { entry in
            Text(entry.title)
                .widgetURL(AppLinkPolicy.widgetURL)
        }
    }
}

private struct JZWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> JZWidgetEntry {
        entry(for: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (JZWidgetEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JZWidgetEntry>) -> Void) {
        let entries = [entry(for: Date())]
        completion(Timeline(entries: entries,
                            policy: .after(WidgetPolicies.nextRefresh(after: Date()))))
    }

    private func entry(for date: Date) -> JZWidgetEntry {
        JZWidgetEntry(date: date,
                      title: WidgetPolicies.groupTitle(for: date),
                      songs: WidgetPolicies.picks(for: date))
    }
}
"""

GREEN_APP_DELEGATE = """import UIKit
import UserNotifications
import JZCore

/// 绿样本：通知点击只投 .openDownloads；注释里提 IntentInbox / onOpenURL / AVAudioSession 不算。
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { await IntentInbox.shared.post(.openDownloads) }
        completionHandler()
    }
}
"""

GREEN_APP_ENTRY = """import SwiftUI
import JZCore
import JZFeatures

/// 绿样本：demo 钩子（DEBUG + JZ_DEMO）经 Inbox；深链交给 RootShellView 的 onOpenURL。
/// 注释里的 onOpenURL / jzmusic://discover / IntentInbox 都不算（字符串/代码才判）。
@main
struct JZMusicApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView()
        }
        .task {
            let request = AppIntentRequest.openDownloads
            await IntentInbox.shared.post(request)
        }
    }
}
"""

GREEN_APP_CONTAINER = """import Foundation
import JZCore
import JZDomain
import JZAudio

/// 绿样本：App 组合根唯一构造 CarAudioCoordinator / CarAudioRouteMonitorLive。
/// 注释里的 AVAudioSession / IntentInbox / group.com.jz / CarAudioRouteMonitorLive 不算。
/// DemoMode 的 3 首池内歌名（晴天/稻香/七里香）是 demo 数据，放行（非 demo 文件 ≥5 首才算复制池）。
enum DemoMode {
    static let tracks: [DisplayedTrack] = [
        DisplayedTrack(id: TrackID(platform: "qq", raw: "demo-1"), title: "晴天",
                       artists: ["周杰伦"], album: "叶惠美", duration: 269,
                       coverURL: nil, platform: .qq),
        DisplayedTrack(id: TrackID(platform: "qq", raw: "demo-2"), title: "稻香",
                       artists: ["周杰伦"], album: "魔杰座", duration: 223,
                       coverURL: nil, platform: .qq),
        DisplayedTrack(id: TrackID(platform: "qq", raw: "demo-3"), title: "七里香",
                       artists: ["周杰伦"], album: "七里香", duration: 299,
                       coverURL: nil, platform: .qq),
    ]
}

@MainActor
final class AppContainer {
    let carAudio: CarAudioCoordinator
    private let diagnostics: any DiagnosticsPort

    init(diagnostics: any DiagnosticsPort,
         routes: any CarRouteObserving,
         playback: any PlaybackControlling) {
        self.diagnostics = diagnostics
        let carAudio = CarAudioCoordinator(routes: routes, playback: playback)
        self.carAudio = carAudio
        _ = CarAudioRouteMonitorLive(diagnostics: diagnostics)
    }

    func startCarAudio() async {
        await carAudio.start()
    }
}
"""

GREEN_DEMO_DOWNLOAD = """import Foundation
import JZCore

/// 绿样本：demo 夹具；demo 歌名（即使 6 首都是池内歌名）放行，不算复制池。
enum DemoDownloadSeed {
    static let titles = ["晴天", "七里香", "青花瓷", "稻香", "演员", "后来"]
}
"""

GREEN_AUDIO_SESSION_LIVE = """import Foundation
import AVFoundation

/// 绿样本：唯一会话配置点（AVAudioSession 允许文件）。
final class AudioSessionLive: @unchecked Sendable {
    func activate() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback)
            try session.setActive(true)
        } catch {
            return
        }
    }
}
"""

GREEN_AUDIO_OBSERVER = """import Foundation
import AVFoundation
import JZCore
import JZDomain

/// 绿样本：只读路由通知的 CarAudioRouteMonitorLive（AVAudioSession 允许文件）。
public final class CarAudioRouteMonitorLive: CarRouteObserving, @unchecked Sendable {
    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        _ = AVAudioSession.sharedInstance()
    }

    public func routes() -> AsyncStream<AudioRoute> {
        AsyncStream { _ in }
    }
}
"""

GREEN_UITESTS = """import XCTest

/// 绿样本：UITests 不扫描（IntentInbox() / jzmusic:// / onOpenURL / group.com.jz / CarAudioRules 都不红）。
final class SystemSurfaceUITests: XCTestCase {
    func testProbe() {
        let inbox = IntentInbox()
        let url = URL(string: "jzmusic://discover")!
        _ = url
        _ = "group.com.jz.musichelper"
        _ = "UserDefaults(suiteName:)"
        _ = "application-groups"
        _ = CarAudioRules.self
        _ = inbox
    }
}
"""

GREEN_TESTS = """import XCTest
@testable import JZCore

/// 绿样本：Tests 不扫描（IntentInbox() / jzmusic:// / group.com.jz / WidgetSong( 都不红）。
final class SystemProbeTests: XCTestCase {
    func testInbox() async {
        let inbox = IntentInbox()
        await inbox.post(.playFavorites)
        let items = await inbox.takeAll()
        XCTAssertEqual(items.count, 1)
        _ = "jzmusic://discover"
        _ = "group.com.jz.x"
        _ = "UserDefaults(suiteName:)"
        _ = "application-groups"
        _ = WidgetSong.self
    }
}
"""

GREEN_COMMENTS = """import Foundation

/// 绿样本：注释/块注释/多行字符串里的代码类同形词不算（R1/R2/R3 禁词、onOpenURL、AVAudioSession、
/// CarAudioRules、WidgetSong(、WidgetPolicies.groups、IntentInbox、PlaybackEngine、UserDefaults、
/// UserDefaults(suiteName:)、group.com.jz、application-groups、jzmusic://discover 都只出现在注释/字符串里）。
/*
 onOpenURL { _ in }
 IntentInbox.shared.post(.playFavorites)
 jzmusic://discover
 group.com.jz.musichelper
 application-groups
 UserDefaults(suiteName: "x")
 AVAudioSession.sharedInstance()
 CarAudioRules.action(enabled: true, phase: .idle, hasCurrentTrack: false, route: .unknown, snapshot: nil)
 WidgetSong(title: "a", artist: "b")
 WidgetPolicies.groups
 PlayerModel()
 PlaybackEngine()
 URLSession.shared
 FileManager.default
 UIApplication.shared
 DiscoverCatalog
 hotSeedWords
 */
public enum ProbeComments {
    public static let note = \"\"\"
    IntentInbox.shared.post(.playFavorites); onOpenURL; AVAudioSession; WidgetSong(title: "a", artist: "b");
    CarAudioRules.action; WidgetPolicies.groups; PlaybackEngine; DiscoverCatalog; hotSeedWords
    \"\"\"
}
"""


def _green_files() -> dict[str, str]:
    return {
        APP_INFO_PLIST: GREEN_INFO_PLIST,
        WIDGET_INFO_PLIST: GREEN_WIDGET_INFO_PLIST,
        ENTITLEMENTS: GREEN_ENTITLEMENTS,
        PBXPROJ: GREEN_PBXPROJ,
        INTENTS_FILE: GREEN_INTENTS,
        INBOX_FILE: GREEN_INBOX,
        APPLINK_FILE: GREEN_APPLINK,
        WIDGET_POLICIES_FILE: GREEN_WIDGET_POLICIES,
        CAR_POLICIES_FILE: GREEN_CAR_POLICIES,
        CAR_COORDINATOR_FILE: GREEN_CAR_COORDINATOR,
        ROUTER_FILE: GREEN_ROUTER,
        ROOTSHELL_FILE: GREEN_ROOTSHELL,
        WIDGET_MAIN_FILE: GREEN_WIDGET,
        APP_DELEGATE_FILE: GREEN_APP_DELEGATE,
        APP_ENTRY_FILE: GREEN_APP_ENTRY,
        APP_CONTAINER_FILE: GREEN_APP_CONTAINER,
        AUDIO_SESSION_LIVE_FILE: GREEN_AUDIO_SESSION_LIVE,
        AUDIO_OBSERVER_FILE: GREEN_AUDIO_OBSERVER,
        "ios-v3/App/DemoDownload.swift": GREEN_DEMO_DOWNLOAD,
        UITESTS: GREEN_UITESTS,
        TESTS: GREEN_TESTS,
        f"{CORE}/ProbeComments.swift": GREEN_COMMENTS,
    }


# ---------------------------------------------------------------------------
# 考试执行
# ---------------------------------------------------------------------------

def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _line_of(text: str, needle: str, start: int = 0) -> int:
    return text.count("\n", 0, text.index(needle, start)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G28]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G28]"


def _at_after(rel: str, sample: str, anchor: str, needle: str) -> str:
    """从 anchor 之后找 needle 的位置串（同名 token 在文件前面已出现过时用）。"""
    start = sample.index(anchor)
    return f"{rel}:{_line_of(sample, needle, start)}: [G28]"


def _replace_once(text: str, old: str, new: str) -> str:
    assert old in text, f"样本里找不到要替换的片段：{old!r}"
    return text.replace(old, new, 1)


STATS = {"red": 0, "green": 0}


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None,
                    must_contain: list[str] | None = None) -> None:
    STATS["red"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:900]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:900]}")
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")
        if expect_count is not None:
            actual = out.count(": [G28]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:900]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None,
               must_contain: list[str] | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count, must_contain)


def _check_green_tree(failures: list[str], name: str, files: dict[str, str]) -> None:
    STATS["green"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:900]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    _check_green_tree(failures, name, {rel: sample})


def _check_exit(failures: list[str], name: str, files: dict[str, str],
                expected: int, must_contain: list[str] | None = None) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != expected:
            failures.append(f"{name} 期望 exit {expected}，实际 {code}\n{out[:900]}")
            return
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")


def _red_in_green(failures: list[str], name: str, rel: str, sample: str,
                  needles: list[str], expect_count: int | None = None,
                  must_contain: list[str] | None = None) -> None:
    files = _green_files()
    files[rel] = sample
    _check_red_tree(failures, name, files, needles, expect_count, must_contain)


def _green_plus(failures: list[str], name: str, extra: dict[str, str]) -> None:
    files = _green_files()
    files.update(extra)
    _check_green_tree(failures, name, files)


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：Intents 只经 Inbox =================
    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        let player = PlayerModel()\n"
        "        _ = URLSession.shared\n"
        "        await player.playAll([], origin: .favorites)\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "R1PerformDirectPlayer", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "let player = PlayerModel()"),
         _at(INTENTS_FILE, sample, "_ = URLSession.shared"),
         "G28 R1"], expect_count=2,
        must_contain=["PlayerModel", "URLSession"],
    )

    banned = [
        ("PlaybackEngine", "_ = PlaybackEngine.self"),
        ("QueueStarter", "_ = QueueStarter.self"),
        ("RootViewModel", "_ = RootViewModel.self"),
        ("SearchModel", "_ = SearchModel.self"),
        ("RecognizeModel", "_ = RecognizeModel.self"),
        ("FileManager", "_ = FileManager.default"),
        ("UserDefaults", "_ = UserDefaults.standard"),
        ("AVAudioSession", "_ = AVAudioSession.sharedInstance()"),
        ("UIApplication", "_ = UIApplication.shared"),
    ]
    probe = "\n\n// 变异：Intent 文件出现执行层/系统 API（G28 drill 用同类形态）\nenum G28BannedProbe {\n    static func touch() {\n"
    probe += "".join(f"        {line}\n" for _token, line in banned)
    probe += "    }\n}\n"
    sample = GREEN_INTENTS.rstrip() + "\n" + probe
    _red_in_green(
        failures, "R1BannedTokensAll", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, line) for _token, line in banned],
        # 9 个 R1 禁词 + `AVAudioSession` 同时命中 R6（Intent 文件也不得碰会话；两闸规则重叠双报）。
        expect_count=len(banned) + 1,
        must_contain=["PlaybackEngine", "UIApplication", "G28 R1", "G28 R6"],
    )

    sample = _replace_once(
        GREEN_INTENTS, "import JZCore\n",
        "import JZCore\nimport JZFeatures\nimport JZDomain\nimport UIKit\n",
    )
    _red_in_green(
        failures, "R1BadImports", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "import JZFeatures"),
         _at(INTENTS_FILE, sample, "import JZDomain"),
         _at(INTENTS_FILE, sample, "import UIKit")],
        expect_count=3,
        must_contain=["只许 `AppIntents` / `Foundation` / `JZCore`"],
    )

    sample = _replace_once(GREEN_INTENTS, "static var openAppWhenRun: Bool = true",
                           "static var openAppWhenRun: Bool = false")
    _red_in_green(
        failures, "R1OpenAppWhenRunFalse", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "openAppWhenRun: Bool = false"), "G28 R1"],
        expect_count=1, must_contain=["openAppWhenRun", "必须为 `true`"],
    )

    sample = _replace_once(GREEN_INTENTS, "    static var openAppWhenRun: Bool = true\n\n", "")
    _red_in_green(
        failures, "R1OpenAppWhenRunMissing", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "struct PlayFavoritesIntent: AppIntent")],
        expect_count=1, must_contain=["缺 `openAppWhenRun = true`"],
    )

    sample = _replace_once(GREEN_INTENTS, "static var openAppWhenRun: Bool { true }",
                           "static var openAppWhenRun: Bool { false }")
    _red_in_green(
        failures, "R1OpenAppWhenRunComputedFalse", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "openAppWhenRun: Bool { false }")],
        expect_count=1, must_contain=["必须为 `true`"],
    )

    sample = GREEN_INTENTS.rstrip() + "\n\nenum G28OpenProbe {\n    static let openAppWhenRun = false\n}\n"
    _red_in_green(
        failures, "R1OpenAppWhenRunFalseOutsideType", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "static let openAppWhenRun = false")],
        expect_count=1, must_contain=["必须为 `true`"],
    )

    # T131 R1：灵动岛「重试」在失败/没听出后 45 秒窗口内后台运行（复用保活会话，不切 App）→
    # 必须 openAppWhenRun = false + LiveActivityIntent + AudioRecordingIntent + postAndWaitForHandling。
    sample = _replace_once(
        GREEN_INTENTS,
        "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {\n"
        "    static var openAppWhenRun: Bool = false",
        "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {\n"
        "    static var openAppWhenRun: Bool = true",
    )
    _red_in_green(
        failures, "R1RetryMustRunInBackground", INTENTS_FILE, sample,
        [_at_after(INTENTS_FILE, sample, "struct RetryRecognitionIntent",
                   "openAppWhenRun: Bool = true"),
         _at(INTENTS_FILE, sample, "struct RetryRecognitionIntent")],
        # 改回 true：既报「必须为 false」，又因没有任何 false 再报「缺 openAppWhenRun = false」。
        expect_count=2, must_contain=["必须为 `false`", "缺 `openAppWhenRun = false`"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "await IntentInbox.shared.postAndWaitForHandling(.retryRecognition)",
        "await IntentInbox.shared.post(.retryRecognition)",
    )
    _red_in_green(
        failures, "R1RetryMustWaitForHandling", INTENTS_FILE, sample,
        [_at_after(INTENTS_FILE, sample, "struct RetryRecognitionIntent",
                   "await IntentInbox.shared.post(.retryRecognition)")],
        expect_count=1, must_contain=["postAndWaitForHandling", "音频会话来不及激活"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {",
        "struct RetryRecognitionIntent: AppIntent, AudioRecordingIntent {",
    )
    _red_in_green(
        failures, "R1RetryLiveActivityProtocolMissing", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample,
             "struct RetryRecognitionIntent: AppIntent, AudioRecordingIntent {")],
        expect_count=1, must_contain=["RetryRecognitionIntent", "LiveActivityIntent"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent, AudioRecordingIntent {",
        "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent {",
    )
    _red_in_green(
        failures, "R1RetryAudioRecordingProtocolMissing", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample,
             "struct RetryRecognitionIntent: AppIntent, LiveActivityIntent {")],
        expect_count=1, must_contain=["RetryRecognitionIntent", "AudioRecordingIntent"],
    )

    # 后台小卡 Intent（取消识别）必须 postAndWaitForHandling：只 post 会返回后挂起 App。
    sample = _replace_once(
        GREEN_INTENTS,
        "await IntentInbox.shared.postAndWaitForHandling(.cancelRecognition)",
        "await IntentInbox.shared.post(.cancelRecognition)",
    )
    _red_in_green(
        failures, "R1CancelMustWaitForHandling", INTENTS_FILE, sample,
        [_at_after(INTENTS_FILE, sample, "struct CancelRecognitionIntent",
                   "await IntentInbox.shared.post(.cancelRecognition)")],
        expect_count=1,
        must_contain=["postAndWaitForHandling", "音频会话来不及激活"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "struct CancelRecognitionIntent: AppIntent, LiveActivityIntent {",
        "struct CancelRecognitionIntent: AppIntent {",
    )
    _red_in_green(
        failures, "R1CancelLiveActivityProtocolMissing", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample,
             "struct CancelRecognitionIntent: AppIntent {")],
        expect_count=1, must_contain=["CancelRecognitionIntent", "LiveActivityIntent"],
    )

    # 前台 Intent 不许用 postAndWaitForHandling（只留给后台小卡动作）。
    sample = _replace_once(
        GREEN_INTENTS,
        "await IntentInbox.shared.post(.playFavorites)",
        "await IntentInbox.shared.postAndWaitForHandling(.playFavorites)",
    )
    _red_in_green(
        failures, "R1ForegroundIntentMustPlainPost", INTENTS_FILE, sample,
        [_at_after(INTENTS_FILE, sample, "struct PlayFavoritesIntent",
                   "await IntentInbox.shared.postAndWaitForHandling(.playFavorites)")],
        expect_count=1,
        must_contain=["前台 Intent", "postAndWaitForHandling"],
    )

    extra = (
        "\nstruct ExtraIntent: AppIntent {\n"
        "    static var openAppWhenRun: Bool = true\n"
        "    func perform() async throws -> some IntentResult {\n"
        "        await IntentInbox.shared.post(.openDownloads)\n"
        "        return .result()\n"
        "    }\n"
        "}\n"
    )
    sample = GREEN_INTENTS.rstrip() + "\n" + extra
    _red_in_green(
        failures, "R1UnknownIntentType", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "struct ExtraIntent: AppIntent")],
        expect_count=1,
        must_contain=["ExtraIntent",
                      "只许 PlayFavoritesIntent / StartRecognitionIntent / RetryRecognitionIntent / "
                      "CancelRecognitionIntent / PlayRecognizedIntent / "
                      "ToggleRecognizedFavoriteIntent / SearchMusicIntent"],
    )

    sample = GREEN_INTENTS[:GREEN_INTENTS.index("struct SearchMusicIntent: AppIntent")].rstrip() + "\n"
    _red_in_green(
        failures, "R1MissingIntentType", INTENTS_FILE, sample,
        [f"{INTENTS_FILE}:1: [G28]"],
        expect_count=1, must_contain=["缺 `SearchMusicIntent: AppIntent`"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "    func perform() async throws -> some IntentResult {\n"
        "        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)\n"
        "        guard !trimmed.isEmpty else { return .result() }\n"
        "        await IntentInbox.shared.post(.search(trimmed))\n"
        "        return .result()\n"
        "    }\n",
        "",
    )
    _red_in_green(
        failures, "R1MissingPerform", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "struct SearchMusicIntent: AppIntent")],
        expect_count=1, must_contain=["缺 `perform()`"],
    )

    sample = _replace_once(GREEN_INTENTS, "await IntentInbox.shared.post(.playFavorites)",
                           "await IntentInbox.shared.post(.startRecognition)")
    _red_in_green(
        failures, "R1WrongPostCase", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await IntentInbox.shared.post(.startRecognition)")],
        expect_count=1, must_contain=["不匹配", "期望 `.playFavorites"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.search(trimmed))\n",
        "",
    )
    _red_in_green(
        failures, "R1PerformNoPost", INTENTS_FILE, sample,
        [_at_after(INTENTS_FILE, sample, "struct SearchMusicIntent", "func perform()")],
        expect_count=1, must_contain=["未调用 `IntentInbox.shared.post"],
    )

    other_intent = """import AppIntents
import JZCore

struct SearchMusicIntent: AppIntent {
    static var openAppWhenRun: Bool = true
    @Parameter(title: "关键词") var keyword: String
    func perform() async throws -> some IntentResult {
        await IntentInbox.shared.post(.search(keyword))
        return .result()
    }
}
"""
    files = _green_files()
    files["ios-v3/App/SearchProbe.swift"] = other_intent
    _check_red_tree(
        failures, "R1IntentInWrongFile", files,
        [_at("ios-v3/App/SearchProbe.swift", other_intent, "struct SearchMusicIntent: AppIntent"),
         f"ios-v3/App/SearchProbe.swift:{_line_of(other_intent, 'await IntentInbox.shared.post')}: [G28]"],
        expect_count=3,
        must_contain=["只许定义在文件名含 `Intent`", "`IntentInbox` 只许出现在", "`post(` 只许在"],
    )

    # ================= R2：Inbox 唯一 =================
    second = "import Foundation\n\nactor SecondInbox {\n    func put() {}\n}\n"
    _red_in_green(
        failures, "R2SecondInboxType", f"{CORE}/SecondInbox.swift", second,
        [_at(f"{CORE}/SecondInbox.swift", second, "actor SecondInbox")],
        expect_count=1, must_contain=["第二个 Inbox 类型", "SecondInbox"],
    )

    decl_out = "import Foundation\n\nactor IntentInbox {\n    func put() {}\n}\n"
    _red_in_green(
        failures, "R2IntentInboxDeclOutside", "ios-v3/App/ExtraInbox.swift", decl_out,
        [_at("ios-v3/App/ExtraInbox.swift", decl_out, "actor IntentInbox")],
        expect_count=1, must_contain=["声明只许在 `JZCore/IntentInbox.swift`"],
    )

    ref_out = "import Foundation\nimport JZCore\n\nenum ProbeBoxTouch {\n    static func touch() async {\n        _ = IntentInbox.shared\n    }\n}\n"
    _red_in_green(
        failures, "R2IntentInboxRefOutside", f"{FEATURES}/Settings/ProbeInboxRef.swift", ref_out,
        [_at(f"{FEATURES}/Settings/ProbeInboxRef.swift", ref_out, "_ = IntentInbox.shared")],
        expect_count=1, must_contain=["`IntentInbox` 只许出现在"],
    )

    take_out = (
        "import Foundation\nimport JZCore\n\nenum ProbeTakeAll {\n"
        "    static func drain() async {\n"
        "        let requests = await IntentInbox.shared.takeAll()\n"
        "        _ = requests\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R2TakeAllOutside", f"{FEATURES}/Search/ProbeTakeAll.swift", take_out,
        [f"{FEATURES}/Search/ProbeTakeAll.swift:{_line_of(take_out, 'let requests')}: [G28]"],
        expect_count=2,
        must_contain=["`IntentInbox` 只许出现在", "`takeAll(` 只许出现在"],
    )

    sample = _replace_once(
        GREEN_ROUTER,
        "    func route(_ request: AppIntentRequest) async {}\n",
        "    func route(_ request: AppIntentRequest) async {}\n\n"
        "    func leak() async {\n"
        "        await IntentInbox.shared.post(.openDownloads)\n"
        "    }\n",
    )
    _red_in_green(
        failures, "R2RouterPost", ROUTER_FILE, sample,
        [_at(ROUTER_FILE, sample, "await IntentInbox.shared.post(.openDownloads)")],
        expect_count=1, must_contain=["AppIntentRouter` 只 `takeAll`"],
    )

    sample = _replace_once(
        GREEN_ROUTER,
        "    func route(_ request: AppIntentRequest) async {}\n",
        "    func route(_ request: AppIntentRequest) async {}\n\n"
        "    func leak() async {\n"
        "        let box = IntentInbox.shared\n"
        "        await box.post(.openDownloads)\n"
        "    }\n",
    )
    _red_in_green(
        failures, "R2RouterPostAlias", ROUTER_FILE, sample,
        [_at(ROUTER_FILE, sample, "await box.post(.openDownloads)")],
        expect_count=1, must_contain=["AppIntentRouter` 只 `takeAll`"],
    )

    post_out = (
        "import Foundation\nimport JZCore\n\nenum ProbePost {\n"
        "    static func leak() async {\n"
        "        await IntentInbox.shared.post(.openDownloads)\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R2PostOutside", f"{FEATURES}/Settings/ProbePost.swift", post_out,
        [f"{FEATURES}/Settings/ProbePost.swift:{_line_of(post_out, 'await IntentInbox.shared.post')}: [G28]"],
        expect_count=2, must_contain=["`IntentInbox` 只许出现在", "`post(` 只许在"],
    )

    sample = _replace_once(
        GREEN_APP_ENTRY,
        "            let request = AppIntentRequest.openDownloads\n",
        "            let request = AppIntentRequest.openDownloads\n"
        "            let inbox = IntentInbox()\n"
        "            _ = inbox\n",
    )
    _red_in_green(
        failures, "R2InboxCtorInAppEntry", APP_ENTRY_FILE, sample,
        [_at(APP_ENTRY_FILE, sample, "let inbox = IntentInbox()")],
        expect_count=1, must_contain=["不得 `IntentInbox(` 自行构造"],
    )

    ctor_other = "import Foundation\nimport JZCore\n\nlet inbox = IntentInbox()\n"
    _red_in_green(
        failures, "R2InboxCtorAndRefInOtherCore", f"{CORE}/ProbeQueue.swift", ctor_other,
        [f"{CORE}/ProbeQueue.swift:{_line_of(ctor_other, 'let inbox = IntentInbox()')}: [G28]"],
        expect_count=2, must_contain=["`IntentInbox` 只许出现在", "不得 `IntentInbox(` 自行构造"],
    )

    sample = _replace_once(
        GREEN_INBOX,
        "// singleton-ok 唯一持有者=App 进程：AppIntent 与 SwiftUI 只能通过它交接",
        "// singleton-ok AppIntent 与 SwiftUI 只能通过它交接",
    )
    _red_in_green(
        failures, "R2SingletonReasonMissingOwner", INBOX_FILE, sample,
        [_at(INBOX_FILE, sample, "public static let shared = IntentInbox()")],
        expect_count=1, must_contain=["唯一持有者"],
    )

    sample = _replace_once(
        GREEN_INBOX,
        "// singleton-ok 唯一持有者=App 进程：AppIntent 与 SwiftUI 只能通过它交接",
        "// singleton-ok",
    )
    _red_in_green(
        failures, "R2SingletonBareMarker", INBOX_FILE, sample,
        [_at(INBOX_FILE, sample, "public static let shared = IntentInbox()")],
        expect_count=1, must_contain=["唯一持有者"],
    )

    sample = _replace_once(
        GREEN_INBOX,
        "    public static let shared = IntentInbox() // singleton-ok 唯一持有者=App 进程：AppIntent 与 SwiftUI 只能通过它交接\n",
        "    // singleton-ok 唯一持有者=App 进程：AppIntent 与 SwiftUI 只能通过它交接\n"
        "    public static let shared = IntentInbox()\n",
    )
    _red_in_green(
        failures, "R2SingletonMarkerPrevLine", INBOX_FILE, sample,
        [_at(INBOX_FILE, sample, "public static let shared = IntentInbox()")],
        expect_count=1, must_contain=["唯一持有者"],
    )

    sample = _replace_once(GREEN_APP_DELEGATE, "IntentInbox.shared.post(.openDownloads)",
                           "IntentInbox.shared.post(.playFavorites)")
    _red_in_green(
        failures, "R2AppDelegateWrongPost", APP_DELEGATE_FILE, sample,
        [_at(APP_DELEGATE_FILE, sample, "IntentInbox.shared.post(.playFavorites)")],
        expect_count=1, must_contain=["只许投", ".openDownloads"],
    )

    sample = _replace_once(
        GREEN_APP_DELEGATE,
        "        Task { await IntentInbox.shared.post(.openDownloads) }\n",
        "",
    )
    _red_in_green(
        failures, "R2AppDelegateMissingPost", APP_DELEGATE_FILE, sample,
        [f"{APP_DELEGATE_FILE}:1: [G28]"],
        expect_count=1, must_contain=["缺 `IntentInbox.shared.post(.openDownloads)`"],
    )

    # 新口径：App 图标长按「听歌识曲」也是系统入口，AppDelegate 允许再投 .startRecognition；
    # 通知点击的 .openDownloads 仍必须在（缺了仍红，见上一条）。
    sample = _replace_once(
        GREEN_APP_DELEGATE,
        "    ) -> Bool {\n        true\n    }\n",
        "    ) -> Bool {\n"
        "        if launchOptions?[.shortcutItem] != nil {\n"
        "            Task { await IntentInbox.shared.post(.startRecognition) }\n"
        "        }\n"
        "        return true\n"
        "    }\n",
    )
    _green_plus(failures, "GreenAppDelegateShortcutStartRecognition",
                {APP_DELEGATE_FILE: sample})

    sample = _replace_once(
        GREEN_ROUTER,
        "        let requests = await IntentInbox.shared.takeAll()\n",
        "        let requests: [AppIntentRequest] = []\n",
    )
    _red_in_green(
        failures, "R2RouterNoTakeAll", ROUTER_FILE, sample,
        [f"{ROUTER_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未调用 `takeAll(`"],
    )

    sample = GREEN_INTENTS.rstrip() + "\n\nactor JZInbox {\n    func put() {}\n}\n"
    _red_in_green(
        failures, "R2SecondInboxInIntents", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "actor JZInbox")],
        expect_count=1, must_contain=["第二个 Inbox 类型", "JZInbox"],
    )

    sample = GREEN_INBOX.rstrip() + "\n\nactor SecondInbox {\n    func put() {}\n}\n"
    _red_in_green(
        failures, "R2SecondInboxInInboxFile", INBOX_FILE, sample,
        [_at(INBOX_FILE, sample, "actor SecondInbox")],
        expect_count=1, must_contain=["第二个 Inbox 类型", "SecondInbox"],
    )

    # ================= R3：Widget 单池只依赖 JZCore =================
    sample = _replace_once(
        GREEN_WIDGET, "import JZCore\n",
        "import JZCore\nimport Foundation\nimport JZUI\n",
    )
    _red_in_green(
        failures, "R3WidgetBadImports", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "import Foundation"),
         _at(WIDGET_MAIN_FILE, sample, "import JZUI")],
        expect_count=2, must_contain=["只许 `SwiftUI` / `WidgetKit` / `JZCore` / `ActivityKit`"],
    )

    # 新口径：识曲后台小卡由系统实时活动呈现；Widget 扩展允许 import ActivityKit（仍不依赖
    # JZUI/JZDomain/JZFeatures/Foundation，不改池来源）。
    sample = _replace_once(GREEN_WIDGET, "import WidgetKit\n", "import WidgetKit\nimport ActivityKit\n")
    _green_plus(failures, "GreenWidgetActivityKitImport", {WIDGET_MAIN_FILE: sample})

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate enum G28WidgetProbe {\n"
        "    static func touch() {\n"
        "        _ = URLSession.shared\n"
        "        _ = FileManager.default\n"
        "        _ = UserDefaults.standard\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R3WidgetForbiddenTokens", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "_ = URLSession.shared"),
         _at(WIDGET_MAIN_FILE, sample, "_ = FileManager.default"),
         _at(WIDGET_MAIN_FILE, sample, "_ = UserDefaults.standard")],
        expect_count=3, must_contain=["URLSession", "FileManager", "UserDefaults"],
    )

    sample = GREEN_WIDGET.rstrip() + "\n\nprivate let g28GroupProbe = \"group.com.jz.musichelper\"\n"
    _red_in_green(
        failures, "R3WidgetGroupToken", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "g28GroupProbe")],
        expect_count=1, must_contain=["Widget 不得出现 App Group 标识", "group.com.jz"],
    )

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate enum G28WidgetGroupProbe {\n"
        "    static let d = UserDefaults(suiteName: \"group.com.jz.musichelper\")\n"
        "}\n"
    )
    _red_in_green(
        failures, "R3WidgetGroupAndSuite", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "UserDefaults(suiteName: \"group.com.jz.musichelper\")")],
        expect_count=3, must_contain=["G28 R3", "G28 R4", "UserDefaults(suiteName:"],
    )

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate enum G28WidgetDiscoverProbe {\n"
        "    static let legacy = DiscoverCatalog.self\n"
        "    static let seeds = hotSeedWords\n"
        "}\n"
    )
    _red_in_green(
        failures, "R3WidgetDiscoverTokens", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "static let legacy = DiscoverCatalog.self"),
         _at(WIDGET_MAIN_FILE, sample, "static let seeds = hotSeedWords")],
        expect_count=2, must_contain=["DiscoverCatalog", "hotSeedWords"],
    )

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate let g28SongProbe = WidgetSong(title: \"自定义\", artist: \"某人\")\n"
    )
    _red_in_green(
        failures, "R3WidgetSongCtorInWidget", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "WidgetSong(title: \"自定义\"")],
        expect_count=1, must_contain=["`WidgetSong(` 构造只许在"],
    )

    sample = GREEN_APP_CONTAINER.rstrip() + (
        "\n\nenum G28PoolCtorProbe {\n"
        "    static let song = WidgetSong(title: \"自定义\", artist: \"某人\")\n"
        "}\n"
    )
    _red_in_green(
        failures, "R3PoolCtorInApp", APP_CONTAINER_FILE, sample,
        [_at(APP_CONTAINER_FILE, sample, "static let song = WidgetSong(title: \"自定义\"")],
        expect_count=1, must_contain=["`WidgetSong(` 构造只许在"],
    )

    group_ctor = "import Foundation\nimport JZCore\n\nenum ProbeGroupCtor {\n    static let g = WidgetSongGroup(title: \"x\", songs: [])\n}\n"
    _red_in_green(
        failures, "R3PoolGroupCtorInCore", f"{CORE}/ProbeGroupCtor.swift", group_ctor,
        [_at(f"{CORE}/ProbeGroupCtor.swift", group_ctor, "WidgetSongGroup(title:")],
        expect_count=1, must_contain=["`WidgetSongGroup(` 构造只许在"],
    )

    sample = GREEN_APP_CONTAINER.rstrip() + (
        "\n\nenum G28PoolRefProbe {\n"
        "    static let pool = WidgetPolicies.groups\n"
        "}\n"
    )
    _red_in_green(
        failures, "R3WidgetPoliciesGroupsOutside", APP_CONTAINER_FILE, sample,
        [_at(APP_CONTAINER_FILE, sample, "static let pool = WidgetPolicies.groups")],
        expect_count=1, must_contain=["WidgetPolicies.groups", "只许 `WidgetPolicies.swift`"],
    )

    sample = _replace_once(GREEN_WIDGET, ".widgetURL(AppLinkPolicy.widgetURL)", ".widgetURL(nil)")
    _red_in_green(
        failures, "R3WidgetMissingAppLinkPolicy", WIDGET_MAIN_FILE, sample,
        [f"{WIDGET_MAIN_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未引用 `AppLinkPolicy`"],
    )

    no_policies = """import SwiftUI
import WidgetKit
import JZCore

struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {
        Text("x").widgetURL(AppLinkPolicy.widgetURL)
    }
}
"""
    _red_in_green(
        failures, "R3WidgetMissingWidgetPolicies", WIDGET_MAIN_FILE, no_policies,
        [f"{WIDGET_MAIN_FILE}:1: [G28]"],
        expect_count=2, must_contain=["未引用 `WidgetPolicies`", "未调用 `WidgetPolicies.picks(`"],
    )

    files = _green_files()
    del files[WIDGET_MAIN_FILE]
    _check_red_tree(
        failures, "R3WidgetMainMissing", files,
        [f"{WIDGET_MAIN_FILE}:1: [G28]"],
        expect_count=1, must_contain=["缺少 `ios-v3/Widget/JZWidgets.swift`"],
    )

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate let g28TitleA = \"晴天\"\n"
        "private let g28TitleB = \"七里香\"\n"
    )
    _red_in_green(
        failures, "R3WidgetPoolTitleLiterals", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "g28TitleA = \"晴天\""),
         _at(WIDGET_MAIN_FILE, sample, "g28TitleB = \"七里香\"")],
        expect_count=2, must_contain=["写死池内歌名"],
    )

    sample = GREEN_WIDGET.rstrip() + "\n\nprivate let g28Pool = [\"a\", \"b\", \"c\"]\n"
    _red_in_green(
        failures, "R3WidgetStringPoolArray", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "private let g28Pool = [\"a\", \"b\", \"c\"]")],
        expect_count=1, must_contain=["字符串的数组字面量"],
    )

    sample = GREEN_WIDGET.rstrip() + "\n\nprivate let g28Pool = [(\"a\", \"b\"), (\"c\", \"d\")]\n"
    _red_in_green(
        failures, "R3WidgetTuplePoolArray", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "private let g28Pool = [(\"a\", \"b\"), (\"c\", \"d\")]")],
        expect_count=2, must_contain=["二字符串元组"],
    )

    copy5 = """import Foundation

enum OtherCatalog {
    static let titles = [
        "晴天", "七里香", "青花瓷", "稻香", "演员",
    ]
}
"""
    _red_in_green(
        failures, "R3PoolCopyNonWidget", f"{CORE}/OtherCatalog.swift", copy5,
        [_at(f"{CORE}/OtherCatalog.swift", copy5, "\"晴天\"")],
        expect_count=1, must_contain=["疑似复制 Widget 静态池", "5 个池内歌名"],
    )

    sample = _pbxproj(("JZCore", "JZUI"))
    _red_in_green(
        failures, "R3PbxprojWidgetExtraDep", PBXPROJ, sample,
        [_at_after(PBXPROJ, sample, "name = JZWidgets;", "/* JZUI */")],
        expect_count=1, must_contain=["含 `JZUI`", "只许 `JZCore`"],
    )

    sample = _pbxproj(("JZUI",))
    _red_in_green(
        failures, "R3PbxprojWidgetNoCoreDep", PBXPROJ, sample,
        [_at_after(PBXPROJ, sample, "name = JZWidgets;", "packageProductDependencies"),
         _at_after(PBXPROJ, sample, "name = JZWidgets;", "/* JZUI */")],
        expect_count=2, must_contain=["未依赖 `JZCore`", "含 `JZUI`"],
    )

    sample = _pbxproj(include_widget=False)
    _red_in_green(
        failures, "R3PbxprojNoWidgetTarget", PBXPROJ, sample,
        [f"{PBXPROJ}:1: [G28]"],
        expect_count=1, must_contain=["未找到 Widget target"],
    )

    sample = _pbxproj(include_widget_deps=False)
    _red_in_green(
        failures, "R3PbxprojWidgetNoDeps", PBXPROJ, sample,
        [_at(PBXPROJ, sample, "AA0000000000000000000041 /* JZWidgets */ = {")],
        expect_count=1, must_contain=["缺 `packageProductDependencies`"],
    )

    no_pool = """import Foundation

public struct WidgetSong: Equatable, Sendable {
    public let title: String
    public let artist: String
}

public enum WidgetPolicies {
    public static let dailyCount = 3
    public static let groups: [WidgetSong] = []
    public static func picks(for date: Date, calendar: Calendar = .current) -> [WidgetSong] { [] }
    public static func groupTitle(for date: Date, calendar: Calendar = .current) -> String { "" }
    public static func nextRefresh(after date: Date, calendar: Calendar = .current) -> Date { date }
}
"""
    _red_in_green(
        failures, "R3WidgetPoliciesNoPool", WIDGET_POLICIES_FILE, no_pool,
        [f"{WIDGET_POLICIES_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未定义 `WidgetSong(...)` 静态池"],
    )

    # ================= R4：无 App Group =================
    ent_group = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>com.apple.security.application-groups</key>
\t<array>
\t\t<string>group.com.jz.musichelper</string>
\t</array>
</dict>
</plist>
"""
    _red_in_green(
        failures, "R4EntitlementsAppGroup", ENTITLEMENTS, ent_group,
        [_at(ENTITLEMENTS, ent_group, "com.apple.security.application-groups"),
         _at(ENTITLEMENTS, ent_group, "group.com.jz.musichelper")],
        expect_count=2, must_contain=["App Group"],
    )

    sample = _replace_once(
        GREEN_INFO_PLIST, "\t<key>CFBundleDisplayName</key>\n",
        "\t<key>ApplicationGroups</key>\n\t<string>group.com.jz.musichelper</string>\n"
        "\t<key>CFBundleDisplayName</key>\n",
    )
    _red_in_green(
        failures, "R4AppInfoPlistGroup", APP_INFO_PLIST, sample,
        [_at(APP_INFO_PLIST, sample, "group.com.jz.musichelper")],
        expect_count=1, must_contain=["App Group", "group.com.jz"],
    )

    sample = _replace_once(
        GREEN_WIDGET_INFO_PLIST, "\t<key>CFBundleDisplayName</key>\n",
        "\t<key>ApplicationGroups</key>\n\t<string>group.com.jz.musichelper</string>\n"
        "\t<key>CFBundleDisplayName</key>\n",
    )
    _red_in_green(
        failures, "R4WidgetInfoPlistGroup", WIDGET_INFO_PLIST, sample,
        [_at(WIDGET_INFO_PLIST, sample, "group.com.jz.musichelper")],
        expect_count=1, must_contain=["App Group"],
    )

    sample = GREEN_PBXPROJ.rstrip() + "\n// group.com.jz.musichelper\n"
    _red_in_green(
        failures, "R4PbxprojGroup", PBXPROJ, sample,
        [_at(PBXPROJ, sample, "group.com.jz.musichelper")],
        expect_count=1, must_contain=["App Group"],
    )

    suite_probe = """import Foundation

enum ProbeStore {
    static func make() -> UserDefaults {
        UserDefaults(suiteName: "com.example.shared") ?? .standard
    }
}
"""
    _red_in_green(
        failures, "R4SuiteName", f"{FEATURES}/Settings/ProbeStore.swift", suite_probe,
        [_at(f"{FEATURES}/Settings/ProbeStore.swift", suite_probe, "UserDefaults(suiteName:")],
        expect_count=1, must_contain=["UserDefaults(suiteName:", "无 App Group"],
    )

    group_swift = """import Foundation

enum ProbeGroup {
    static let a = "group.com.jz.musichelper"
    static let b = "application-groups"
    static let c = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.jz.x")
}
"""
    _red_in_green(
        failures, "R4GroupTokensInSwift", "ios-v3/App/ProbeGroup.swift", group_swift,
        [_at("ios-v3/App/ProbeGroup.swift", group_swift, "group.com.jz.musichelper"),
         _at("ios-v3/App/ProbeGroup.swift", group_swift, "application-groups"),
         _at("ios-v3/App/ProbeGroup.swift", group_swift, "forSecurityApplicationGroupIdentifier")],
        expect_count=4, must_contain=["group.com.jz", "forSecurityApplicationGroupIdentifier"],
    )

    ent_escape = ent_group.replace(
        "<string>group.com.jz.musichelper</string>",
        "<string>group.com.jz.musichelper</string> <!-- gate-g28-ok 验收探针，M8 收口删除 -->",
    )
    _red_in_green(
        failures, "R4ConfigNotEscapable", ENTITLEMENTS, ent_escape,
        [_at(ENTITLEMENTS, ent_escape, "com.apple.security.application-groups"),
         _at(ENTITLEMENTS, ent_escape, "group.com.jz.musichelper")],
        expect_count=2, must_contain=["App Group"],
    )

    # ================= R5：scheme 单一源 =================
    sample = _replace_once(GREEN_INFO_PLIST, "<string>jzmusic</string>", "<string>jzmusic2</string>")
    _red_in_green(
        failures, "R5InfoSchemeWrong", APP_INFO_PLIST, sample,
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["CFBundleURLSchemes", "jzmusic2", "G28 R5"],
    )

    sample = _replace_once(
        GREEN_INFO_PLIST,
        "\t\t\t\t<string>jzmusic</string>\n",
        "\t\t\t\t<string>jzmusic</string>\n\t\t\t\t<string>other</string>\n",
    )
    _red_in_green(
        failures, "R5InfoSchemeExtra", APP_INFO_PLIST, sample,
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["CFBundleURLSchemes", "other"],
    )

    sample = GREEN_INFO_PLIST[:GREEN_INFO_PLIST.index("\t<key>CFBundleURLTypes</key>")] + GREEN_INFO_PLIST[GREEN_INFO_PLIST.index("\t<key>CFBundleURLTypes</key>") + len("\t<key>CFBundleURLTypes</key>\n\t<array>\n\t\t<dict>\n\t\t\t<key>CFBundleURLName</key>\n\t\t\t<string>com.jz.musichelper.deeplink</string>\n\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n\t\t\t\t<string>jzmusic</string>\n\t\t\t</array>\n\t\t</dict>\n\t</array>\n"):]
    _red_in_green(
        failures, "R5InfoNoURLTypes", APP_INFO_PLIST, sample,
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["缺 `CFBundleURLTypes`"],
    )

    sample = _replace_once(
        GREEN_INFO_PLIST,
        "\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n\t\t\t\t<string>jzmusic</string>\n\t\t\t</array>\n",
        "\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<string>jzmusic</string>\n",
    )
    _red_in_green(
        failures, "R5InfoSchemeBadShape", APP_INFO_PLIST, sample,
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["形状不对"],
    )

    _red_in_green(
        failures, "R5InfoPlistUnparsable", APP_INFO_PLIST,
        "<plist><dict><key>CFBundleURLTypes</key>",
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["解析失败", "plistlib"],
    )

    # 只在 XML 注释里出现 CFBundleURLSchemes/jzmusic → plistlib 看不到 → 红（证明不是正则误判）。
    sample = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<!-- CFBundleURLSchemes jzmusic -->
\t<key>CFBundleDisplayName</key>
\t<string>JZ 音乐</string>
</dict>
</plist>
"""
    _red_in_green(
        failures, "R5InfoSchemeOnlyInComment", APP_INFO_PLIST, sample,
        [f"{APP_INFO_PLIST}:1: [G28]"],
        expect_count=1, must_contain=["缺 `CFBundleURLTypes`"],
    )

    sample = _replace_once(GREEN_APPLINK, 'scheme: String = "jzmusic"', 'scheme: String = "jzmusic2"')
    _red_in_green(
        failures, "R5AppLinkSchemeWrong", APPLINK_FILE, sample,
        [_at(APPLINK_FILE, sample, "scheme: String = \"jzmusic2\"")],
        expect_count=1, must_contain=["AppLinkPolicy.scheme", "jzmusic"],
    )

    sample = _replace_once(GREEN_APPLINK, '    public static let scheme: String = "jzmusic"\n', "")
    _red_in_green(
        failures, "R5AppLinkSchemeMissing", APPLINK_FILE, sample,
        [f"{APPLINK_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未找到 `scheme = \"jzmusic\"`"],
    )

    sample = _replace_once(GREEN_APPLINK, "public enum AppLinkPolicy", "public enum LinkPolicy")
    _red_in_green(
        failures, "R5AppLinkPolicyMissing", APPLINK_FILE, sample,
        [f"{APPLINK_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未出现 `AppLinkPolicy`"],
    )

    url_probe = """import Foundation

enum ProbeURL {
    static let link = URL(string: "jzmusic://discover")!
}
"""
    _red_in_green(
        failures, "R5JzmusicLiteralOutside", f"{FEATURES}/Search/ProbeURL.swift", url_probe,
        [_at(f"{FEATURES}/Search/ProbeURL.swift", url_probe, "jzmusic://discover")],
        expect_count=1, must_contain=["`jzmusic://` 字面量", "AppLinkPolicy"],
    )

    sample = GREEN_APP_ENTRY.rstrip() + (
        "\n\nstruct G28DeepLinkProbe {\n"
        "    var body: some View {\n"
        "        Text(\"x\").onOpenURL { _ in }\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R5OnOpenURLInAppEntry", APP_ENTRY_FILE, sample,
        [_at(APP_ENTRY_FILE, sample, ".onOpenURL { _ in }")],
        expect_count=1, must_contain=["`onOpenURL` 只许挂在"],
    )

    two_hooks = """import SwiftUI
import JZFeatures

struct RootShellView: View {
    private let intentRouter: AppIntentRouter

    var body: some View {
        Text("root")
            .onOpenURL { url in
                Task { await intentRouter.handle(url) }
            }
            .onOpenURL { _ in }
    }
}
"""
    _red_in_green(
        failures, "R5OnOpenURLTwice", ROOTSHELL_FILE, two_hooks,
        [_at(ROOTSHELL_FILE, two_hooks, ".onOpenURL { _ in }")],
        expect_count=1, must_contain=["出现 2 处 `onOpenURL`"],
    )

    no_hook = """import SwiftUI
import JZFeatures

struct RootShellView: View {
    private let intentRouter: AppIntentRouter

    var body: some View {
        Text("root")
    }
}
"""
    _red_in_green(
        failures, "R5OnOpenURLMissing", ROOTSHELL_FILE, no_hook,
        [f"{ROOTSHELL_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未挂 `onOpenURL`"],
    )

    # ================= R6：Car 规则复用 =================
    other_car = """import Foundation

enum CarAudioRules {
    static let duplicate = true
}

extension CarAudioAction {}
"""
    _red_in_green(
        failures, "R6CarRulesOutside", f"{DOMAIN}/Audio/OtherCarRules.swift", other_car,
        [_at(f"{DOMAIN}/Audio/OtherCarRules.swift", other_car, "enum CarAudioRules"),
         _at(f"{DOMAIN}/Audio/OtherCarRules.swift", other_car, "extension CarAudioAction")],
        expect_count=2, must_contain=["`CarAudioRules` 声明/extension 只许"],
    )

    sample = _replace_once(
        GREEN_CAR_POLICIES,
        "public enum CarAudioAction: Equatable, Sendable {\n    case none\n    case playCurrent\n    case restore(PlaybackSnapshot)\n    case playHot\n}\n\n",
        "",
    )
    _red_in_green(
        failures, "R6CarActionMissing", CAR_POLICIES_FILE, sample,
        [f"{CAR_POLICIES_FILE}:1: [G28]"],
        expect_count=1, must_contain=["缺 `CarAudioAction` 声明"],
    )

    no_reuse = """import Foundation

public enum CarAudioAction: Equatable, Sendable {
    case none
    case playCurrent
    case restore(PlaybackSnapshot)
    case playHot
}

public enum CarAudioRules {
    public static func action(enabled: Bool, phase: PlaybackPhase, hasCurrentTrack: Bool,
                              route: AudioRoute, snapshot: PlaybackSnapshot?) -> CarAudioAction {
        guard enabled, route.isCarLike else { return .none }
        guard !phase.isActive else { return .none }
        if hasCurrentTrack { return .playCurrent }
        if let snapshot, snapshot.position >= 3, snapshot.duration - snapshot.position >= 8 {
            return .restore(snapshot)
        }
        return .playHot
    }
}
"""
    _red_in_green(
        failures, "R6CarPoliciesNoReuseAndThresholds", CAR_POLICIES_FILE, no_reuse,
        [f"{CAR_POLICIES_FILE}:1: [G28]",
         _at(CAR_POLICIES_FILE, no_reuse, "snapshot.position >= 3"),
         _at(CAR_POLICIES_FILE, no_reuse, "snapshot.duration - snapshot.position >= 8")],
        expect_count=3, must_contain=["PlaybackMemoryRules.isRestorable", "3`/`8` 秒恢复门槛"],
    )

    sample = GREEN_CAR_COORDINATOR.rstrip() + (
        "\n\nextension CarAudioCoordinator {\n"
        "    private func g28BadCheck(_ position: TimeInterval, _ duration: TimeInterval) -> Bool {\n"
        "        position >= 3 && duration - position < 8\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R6ThresholdInCoordinator", CAR_COORDINATOR_FILE, sample,
        [_at(CAR_COORDINATOR_FILE, sample, "position >= 3 && duration - position < 8")],
        expect_count=2, must_contain=["3`/`8` 秒恢复门槛"],
    )

    coord_out = "import Foundation\n\nactor CarAudioCoordinator {\n    func start() async {}\n}\n"
    _red_in_green(
        failures, "R6SecondCoordinator", f"{DOMAIN}/Audio/OtherCoordinator.swift", coord_out,
        [_at(f"{DOMAIN}/Audio/OtherCoordinator.swift", coord_out, "actor CarAudioCoordinator")],
        expect_count=1, must_contain=["`CarAudioCoordinator` 声明只许"],
    )

    sample = _replace_once(
        GREEN_ROOTSHELL,
        "    private let intentRouter: AppIntentRouter\n",
        "    private let intentRouter: AppIntentRouter\n"
        "    private let coordinator = CarAudioCoordinator(routes: routes, playback: playback)\n",
    )
    _red_in_green(
        failures, "R6CoordinatorCtorInFeatures", ROOTSHELL_FILE, sample,
        [_at(ROOTSHELL_FILE, sample, "CarAudioCoordinator(routes: routes, playback: playback)")],
        expect_count=1, must_contain=["`CarAudioCoordinator(` 只许在 App 组合根"],
    )

    sample = _replace_once(
        GREEN_CAR_COORDINATOR,
        "        let action = CarAudioRules.action(enabled: true, phase: .idle,\n"
        "                                          hasCurrentTrack: false, route: route,\n"
        "                                          snapshot: nil)\n",
        "        let action = CarAudioAction.none\n",
    )
    _red_in_green(
        failures, "R6CoordinatorNoRulesAction", CAR_COORDINATOR_FILE, sample,
        [f"{CAR_COORDINATOR_FILE}:1: [G28]"],
        expect_count=1, must_contain=["未调用 `CarAudioRules.action(`"],
    )

    monitor_out = """import Foundation
import AVFoundation

final class CarAudioRouteMonitorLive: @unchecked Sendable {
    func routes() {}
}
"""
    _red_in_green(
        failures, "R6MonitorOutside", f"{AUDIO}/CarMonitorProbe.swift", monitor_out,
        [_at(f"{AUDIO}/CarMonitorProbe.swift", monitor_out, "final class CarAudioRouteMonitorLive")],
        expect_count=1, must_contain=["`CarAudioRouteMonitorLive` 声明只许"],
    )

    monitor_ctor_out = """import Foundation
import JZCore

enum ProbeMonitorCtor {
    static func make() -> CarAudioRouteMonitorLive {
        CarAudioRouteMonitorLive()
    }
}
"""
    _red_in_green(
        failures, "R6MonitorCtorInCore", f"{CORE}/ProbeMonitorCtor.swift", monitor_ctor_out,
        [_at(f"{CORE}/ProbeMonitorCtor.swift", monitor_ctor_out, "CarAudioRouteMonitorLive()")],
        expect_count=1, must_contain=["`CarAudioRouteMonitorLive(` 只许在 App 组合根"],
    )

    observer_no_monitor = """import Foundation
import AVFoundation

enum AudioRouteMapping {
    static func currentRoute() {
        _ = AVAudioSession.sharedInstance()
    }
}
"""
    _red_in_green(
        failures, "R6ObserverMissingMonitor", AUDIO_OBSERVER_FILE, observer_no_monitor,
        [f"{AUDIO_OBSERVER_FILE}:1: [G28]"],
        expect_count=1, must_contain=["缺 `CarAudioRouteMonitorLive` 声明"],
    )

    sample = _replace_once(
        GREEN_APP_CONTAINER,
        "        let carAudio = CarAudioCoordinator(routes: routes, playback: playback)\n"
        "        self.carAudio = carAudio\n",
        "        self.carAudio = CarAudioCoordinator.shared\n",
    )
    _red_in_green(
        failures, "R6AppMissingCoordinatorCtor", APP_CONTAINER_FILE, sample,
        [f"{APP_CONTAINER_FILE}:1: [G28]"],
        expect_count=1, must_contain=["App 组合根未构造 `CarAudioCoordinator(`"],
    )

    sample = _replace_once(
        GREEN_APP_CONTAINER,
        "        _ = CarAudioRouteMonitorLive(diagnostics: diagnostics)\n",
        "",
    )
    _red_in_green(
        failures, "R6AppMissingMonitorCtor", APP_CONTAINER_FILE, sample,
        [f"{APP_CONTAINER_FILE}:1: [G28]"],
        expect_count=1, must_contain=["App 组合根未构造 `CarAudioRouteMonitorLive(`"],
    )

    sample = GREEN_CAR_COORDINATOR.rstrip() + (
        "\n\nextension CarAudioCoordinator {\n"
        "    private func g28TouchSession() {\n"
        "        _ = AVAudioSession.sharedInstance()\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R6AVAudioSessionInCoordinator", CAR_COORDINATOR_FILE, sample,
        [_at(CAR_COORDINATOR_FILE, sample, "_ = AVAudioSession.sharedInstance()")],
        expect_count=1, must_contain=["`AVAudioSession` 只许出现在"],
    )

    session_probe = """import Foundation
import AVFoundation

enum ProbeSession {
    static func touch() {
        _ = AVAudioSession.sharedInstance()
    }
}
"""
    _red_in_green(
        failures, "R6AVAudioSessionInFeatures", f"{FEATURES}/Settings/ProbeSession.swift", session_probe,
        [_at(f"{FEATURES}/Settings/ProbeSession.swift", session_probe, "_ = AVAudioSession.sharedInstance()")],
        expect_count=1, must_contain=["`AVAudioSession` 只许出现在"],
    )

    # ================= 逃逸：无效形态仍红 =================
    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        await PlayerModel().refresh() // gate-g28-ok\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "EscapeBareMarker", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await PlayerModel().refresh() // gate-g28-ok")],
        expect_count=1, must_contain=["PlayerModel"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        // gate-g28-ok 验收探针，M8 收口删除\n"
        "        await PlayerModel().refresh()\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "EscapePrevLine", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await PlayerModel().refresh()")],
        expect_count=1, must_contain=["PlayerModel"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        await PlayerModel().refresh() /* gate-g28-ok 验收探针，M8 收口删除 */\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "EscapeBlockComment", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await PlayerModel().refresh()")],
        expect_count=1, must_contain=["PlayerModel"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        await PlayerModel().refresh(); let probe = \"// gate-g28-ok 验收探针，M8 收口删除\"\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "EscapeInsideString", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await PlayerModel().refresh(); let probe")],
        expect_count=1, must_contain=["PlayerModel"],
    )

    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        await PlayerModel().refresh() // gate-g27-ok 验收探针，M7 收口删除\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    _red_in_green(
        failures, "EscapeOtherGateMarker", INTENTS_FILE, sample,
        [_at(INTENTS_FILE, sample, "await PlayerModel().refresh() // gate-g27-ok")],
        expect_count=1, must_contain=["PlayerModel"],
    )

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nprivate enum G28EscapeSameLineProbe {\n"
        "    static let a = URLSession.shared // gate-g28-ok 验收探针，M8 收口删除\n"
        "    static let b = FileManager.default\n"
        "}\n"
    )
    _red_in_green(
        failures, "EscapeOnlySameLine", WIDGET_MAIN_FILE, sample,
        [_at(WIDGET_MAIN_FILE, sample, "static let b = FileManager.default")],
        expect_count=1, must_contain=["FileManager"],
    )

    # ================= 绿样本：同行逃逸（带理由） =================
    sample = _replace_once(
        GREEN_INTENTS,
        "        await IntentInbox.shared.post(.playFavorites)\n",
        "        await PlayerModel().refresh() // gate-g28-ok 验收探针，M8 收口删除\n"
        "        await IntentInbox.shared.post(.playFavorites)\n",
    )
    files = _green_files()
    files[INTENTS_FILE] = sample
    _check_green_tree(failures, "EscapeOkR1IntentDirect", files)

    sample = GREEN_ROOTSHELL.rstrip() + (
        "\n\nextension RootShellView {\n"
        "    func g28ProbeBox() async {\n"
        "        let box = IntentInbox.shared // gate-g28-ok 验收探针，M8 收口删除\n"
        "        _ = box\n"
        "    }\n"
        "}\n"
    )
    files = _green_files()
    files[ROOTSHELL_FILE] = sample
    _check_green_tree(failures, "EscapeOkR2InboxRef", files)

    sample = GREEN_WIDGET.rstrip() + (
        "\n\nimport JZUI // gate-g28-ok 验收探针，M8 收口删除\n"
        "private let g28EscPool = [\"a\", \"b\", \"c\"] // gate-g28-ok 验收探针，M8 收口删除\n"
    )
    files = _green_files()
    files[WIDGET_MAIN_FILE] = sample
    _check_green_tree(failures, "EscapeOkR3WidgetImportAndArray", files)

    group_esc = """import Foundation

enum ProbeGroupEsc {
    static let g = "group.com.jz.x" // gate-g28-ok 验收探针，M8 收口删除
}
"""
    files = _green_files()
    files["ios-v3/App/ProbeGroupEsc.swift"] = group_esc
    _check_green_tree(failures, "EscapeOkR4GroupToken", files)

    url_esc = """import Foundation

enum ProbeURLEsc {
    static let link = "jzmusic://discover" // gate-g28-ok 验收探针，M8 收口删除
}
"""
    hook_esc = GREEN_APP_ENTRY.rstrip() + (
        "\n\nstruct G28HookEscProbe {\n"
        "    var body: some View {\n"
        "        Text(\"x\").onOpenURL { _ in } // gate-g28-ok 验收探针，M8 收口删除\n"
        "    }\n"
        "}\n"
    )
    files = _green_files()
    files[f"{FEATURES}/Search/ProbeURLEsc.swift"] = url_esc
    files[APP_ENTRY_FILE] = hook_esc
    _check_green_tree(failures, "EscapeOkR5LiteralsAndOnOpenURL", files)

    sample = GREEN_CAR_COORDINATOR.rstrip() + (
        "\n\nextension CarAudioCoordinator {\n"
        "    private func g28TouchSessionEsc() {\n"
        "        _ = AVAudioSession.sharedInstance() // gate-g28-ok 验收探针，M8 收口删除\n"
        "    }\n"
        "}\n"
    )
    files = _green_files()
    files[CAR_COORDINATOR_FILE] = sample
    _check_green_tree(failures, "EscapeOkR6AVAudioSession", files)

    # ================= 绿样本：合规写法不误伤 =================
    _check_green_tree(failures, "GreenFullContractTree", _green_files())

    below = """import Foundation

enum OtherCatalogBelowThreshold {
    static let titles = ["晴天", "七里香", "青花瓷", "稻香"]
}
"""
    _green_plus(failures, "GreenPoolCopyBelowThreshold", {f"{CORE}/OtherCatalog.swift": below})

    plist_not_regex = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<!-- CFBundleURLSchemes jzmusic2（注释里写旧值不算；plistlib 只认真实 key） -->
\t<key>RuntimeNote</key>
\t<string>CFBundleURLSchemes jzmusic2</string>
\t<key>CFBundleURLTypes</key>
\t<array>
\t\t<dict>
\t\t\t<key>CFBundleURLName</key>
\t\t\t<string>com.jz.musichelper.deeplink</string>
\t\t\t<key>CFBundleURLSchemes</key>
\t\t\t<array>
\t\t\t\t<string>jzmusic</string>
\t\t\t</array>
\t\t</dict>
\t</array>
</dict>
</plist>
"""
    _green_plus(failures, "GreenPlistNotRegex", {APP_INFO_PLIST: plist_not_regex})

    out_scope = {
        "ios-v3/Packages/JZCoreKit/.build/Evil.entitlements": ent_group,
        "ios-v3/Packages/JZCoreKit/.build/Evil.swift": "let x = IntentInbox()\n",
        "ios-v3/UITests/ProbeUITests.swift": GREEN_UITESTS,
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/ProbeTests.swift": GREEN_TESTS,
    }
    _green_plus(failures, "GreenOutOfScopeBuildUITestsTests", out_scope)

    # ================= 锚点缺失：逐个红在期望路径第 1 行 =================
    for rel in (
        INTENTS_FILE, INBOX_FILE, APPLINK_FILE, WIDGET_POLICIES_FILE,
        ROUTER_FILE, ROOTSHELL_FILE, CAR_POLICIES_FILE, CAR_COORDINATOR_FILE,
        APP_DELEGATE_FILE, AUDIO_OBSERVER_FILE,
    ):
        files = _green_files()
        del files[rel]
        _check_red_tree(
            failures, f"AnchorMissing:{rel.rsplit('/', 1)[-1]}", files,
            [f"{rel}:1: [G28]"], expect_count=1,
            must_contain=["G28 R"],
        )

    # ================= 环境/坏配置：不静默绿 =================
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        code, out = _run(root)
        if code != 0:
            failures.append(f"空仓库应绿：exit={code}\n{out[:600]}")
        elif "扫描 0 个 Swift 文件" not in out:
            failures.append(f"空仓库输出异常：\n{out[:600]}")

    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "README.md", "# 没有 ios-v3 的仓\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"没有 ios-v3 的目标目录应绿：exit={code}\n{out[:600]}")

    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root) / "missing")
        if code != 2:
            failures.append(f"仓库根不存在应 exit 2：exit={code}\n{out[:600]}")

    # ios-v3 存在但缺 Info.plist / Widget Info.plist / project.pbxproj → exit 2（不静默绿）。
    for missing_rel in (APP_INFO_PLIST, WIDGET_INFO_PLIST, PBXPROJ):
        files = _green_files()
        del files[missing_rel]
        _check_exit(
            failures, f"MissingRequiredFile:{missing_rel.rsplit('/', 1)[-1]}", files, 2,
            must_contain=["无法执行", missing_rel],
        )

    # 有 ios-v3 但只剩配置文件（无 Swift 锚点）→ exit 1，报缺文件（不静默绿）。
    config_only = {k: v for k, v in _green_files().items()
                   if k in (APP_INFO_PLIST, WIDGET_INFO_PLIST, PBXPROJ, ENTITLEMENTS)}
    _check_exit(
        failures, "IosV3ButNoSwiftAnchors", config_only, 1,
        must_contain=[f"{INBOX_FILE}:1: [G28]", f"{WIDGET_MAIN_FILE}:1: [G28]"],
    )

    if failures:
        print("❌ G28 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G28 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 环境断言；"
          "R1 Intents 只经 Inbox；R2 Inbox 唯一；R3 Widget 单池只依赖 JZCore；R4 无 App Group；"
          "R5 scheme 单一源；R6 Car 规则复用；逃逸：同行带理由绿、裸标记/上一行/块注释/字符串/其它闸/"
          "仅放行同一行/配置类仍红；缺锚点/缺配置/空仓/根不存在 按口径红/exit 2/绿/exit 2）")
    return 0


if __name__ == "__main__":
    sys.exit(main())

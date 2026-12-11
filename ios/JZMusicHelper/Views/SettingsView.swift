import SwiftUI
import UIKit
















struct SettingsView: View {


    @State private var exportNote: String?

    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player

    @Environment(MyPlaylistStore.self) private var myPlaylists
    @EnvironmentObject private var downloads: DownloadManager

    @State private var lyricsCacheCount = 0
    @State private var playbackCacheCount = 0
    @State private var playbackCacheMB = 0
    @State private var showClearLyricsConfirm = false

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section("外观") {
                Picker("外观", selection: $settings.appearance) {
                    ForEach(SettingsStore.Appearance.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("appearance-picker")
            }

            Section("播放") {
                Toggle("车载自动播放", isOn: $settings.carAutoPlay)
                Text("连上车载蓝牙或车机后自动开始放：上次没播完的从断开的地方接着放，没有就放热门歌单。App 被系统杀掉之后需要先打开一次。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                NavigationLink {
                    PlaybackDiagnosticsView()
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("播放诊断")
                            .foregroundStyle(.primary)
                        Spacer(minLength: Tokens.Spacing.xs)
                        Text("最近 200 条")
                            .foregroundStyle(.secondary)
                    }
                }
                Text("在线播放固定\(PlaybackQualityRules.label)。卡歌、播完不换下一首时，进「播放诊断」复制那段记录——每行都有时间戳和当时的 App 状态。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }


            Section("存储") {
                Toggle("iCloud 备份", isOn: $settings.iCloudBackup)
                Text(settings.iCloudBackup
                     ? "已开启：下载与导入的音乐会随 iCloud 备份，换机/重装能恢复，但会占用 iCloud 空间。"
                     : "已关闭（默认）：不占 iCloud、不拖慢备份；**重装 App 或换机会丢本地文件**（在线收藏和歌单不受影响）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)


                Button {
                    let ok = LibraryStore.shared.exportDiagnosticsCopy()
                    exportNote = ok
                        ? "已导出到「文件 › JZ 音乐 › 诊断」，把里面最新那几个 JSON 发给开发即可。"
                        : "导出失败：还没有收藏数据？"
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("导出收藏数据（排查重复用）")
                            .foregroundStyle(.primary)
                        Spacer(minLength: Tokens.Spacing.xs)
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(.secondary)
                    }
                }
                if let exportNote {
                    Text(exportNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }



            Section("歌单") {
                NavigationLink {
                    ImportPlaylistView()
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("导入歌单")
                            .foregroundStyle(.primary)
                        Spacer(minLength: Tokens.Spacing.xs)
                        Text(myPlaylists.isEmpty
                             ? "QQ / 网易 / 酷我 / 酷狗"
                             : "已导入 \(myPlaylists.playlists.count) 个")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }



            Section("心动模式") {
                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("熟悉度")
                        Spacer(minLength: 0)
                        Text(familiarityText)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.heartbeatOldShare,
                           in: HeartbeatRules.minOldShare...HeartbeatRules.maxOldShare,
                           step: 0.05)
                        .accessibilityLabel("心动模式熟悉度")
                        .accessibilityValue(familiarityText)
                }
                Text("向左更多没听过的新歌，向右更多你收藏 / 下载过的歌。播放页把模式切到「心动模式」后生效，按你的下载、收藏、搜索与播放历史逐首挑歌。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LabeledContent("不感兴趣", value: "\(player.heartbeat.dislikedCount) 首")
                Button("恢复被减少推荐的歌") {
                    player.heartbeat.clearDislikes()
                }
                .disabled(player.heartbeat.dislikedCount == 0)
            }

            Section("歌词") {
                Picker("歌词字号", selection: $settings.lyricFontScale) {
                    ForEach(SettingsStore.LyricFontScale.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                Stepper("可缓存歌曲数量：\(settings.lyricsCacheLimit) 首",
                        value: $settings.lyricsCacheLimit,
                        in: LyricsCacheRules.minLimit...LyricsCacheRules.maxLimit,
                        step: LyricsCacheRules.step)
                Text("歌词缓存最多留这么多首，超出后先丢最旧的（丢了大不了重下）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LabeledContent("已缓存", value: "\(lyricsCacheCount) 首")
                Button("清空歌词缓存", role: .destructive) {
                    showClearLyricsConfirm = true
                }
            }

            Section("播放缓存") {
                Stepper("可缓存歌曲数量：\(settings.playbackCacheLimit) 首",
                        value: $settings.playbackCacheLimit,
                        in: PlaybackCacheRules.minLimit...PlaybackCacheRules.maxLimit,
                        step: 5)
                Text("听过的歌整首留在本地（约 \(PlaybackCacheRules.estimatedMB(limit: settings.playbackCacheLimit)) MB），"
                     + "再听时直接本地播放，断网也能听；满了就挤掉最早缓存的那首（总量不变）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LabeledContent("已缓存", value: "\(playbackCacheCount) 首 · \(playbackCacheMB) MB")
                Button("清空播放缓存", role: .destructive) {
                    PlaybackCache.shared.clear()
                    refreshPlaybackCacheUsage()
                }
            }

            Section("识曲") {
                Picker("聆听时长", selection: $settings.recognizeSeconds) {
                    Text("12 秒").tag(12)
                    Text("15 秒").tag(15)
                    Text("20 秒").tag(20)
                }
                .pickerStyle(.segmented)
            }

            Section("下载") {
                Toggle("仅 Wi-Fi 下载", isOn: $settings.wifiOnlyDownload)
                Toggle("后台下载", isOn: $settings.backgroundDownload)
                LabeledContent("已下载", value: "\(downloads.items.count) 首")




                NavigationLink {
                    DownloadLocationView()
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("保存位置")
                            .foregroundStyle(.primary)
                        Spacer(minLength: Tokens.Spacing.xs)
                        Text(DownloadLocation.currentPathText)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                    }
                }
                Text(DownloadLocation.currentAbsolutePathText)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Section("数据") {
                Button("清空搜索历史（\(library.searchHistory.count) 条）", role: .destructive) {
                    library.clearSearchHistory()
                }
                Button("清空最近播放（\(library.recentSongs.count) 首）", role: .destructive) {
                    library.clearRecent()
                }
                Button("清空识曲历史（\(library.recognizeHistory.count) 首）", role: .destructive) {
                    library.clearRecognizeHistory()
                }
            }

            Section("关于") {
                LabeledContent("应用", value: "JZ 音乐")
                LabeledContent("版本", value: appVersion)
                Text("音乐与歌词来自第三方公开接口（QQ 音乐 / 网易云 / 酷我 / 酷狗），仅供个人使用；版权归各平台所有。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        }
        .safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayerClearance() }
        .scrollContentBackground(.hidden)
        .background(Tokens.Palette.paper)
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.large)
        .task {
            lyricsCacheCount = await LyricsService.shared.cachedCount()
            refreshPlaybackCacheUsage()
        }
        .confirmationDialog("清空 \(lyricsCacheCount) 首歌词缓存？",
                            isPresented: $showClearLyricsConfirm, titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                Task {
                    await LyricsService.shared.clearCache()
                    lyricsCacheCount = await LyricsService.shared.cachedCount()
                }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }


    private func refreshPlaybackCacheUsage() {
        let usage = PlaybackCache.shared.usage()
        playbackCacheCount = usage.count
        playbackCacheMB = Int(usage.bytes / 1_000_000)
    }


    private var familiarityText: String {
        let share = settings.heartbeatOldShare
        if share <= 0.001 { return "全是新歌" }
        let per = max(2, Int((1.0 / share).rounded()))
        return "约 \(per) 首里 1 首旧"
    }
}











struct PlaybackDiagnosticsView: View {

    @State private var entries: [PlaybackTraceEntry] = []

    private var lastLaunchStage: String {
        let stage = UserDefaults.standard.string(forKey: "launch.lastStage") ?? "—"
        let clean = UserDefaults.standard.bool(forKey: "launch.lastExitClean")
        return clean ? "\(stage)（正常切后台）" : "\(stage)（未正常退出，可能是闪退）"
    }

    @State private var copied = false

    var body: some View {
        List {
            Section {
                Text("记录最近 2000 条：播完 → 换曲 → 取源起止 → 起播，以及启动阶段与网易取数失败原因；每条带时间戳与当时的 App 状态（前台 / 后台）。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                LabeledContent("记录条数", value: "\(entries.count) 条")

                LabeledContent("上次启动停在", value: lastLaunchStage)


                LabeledContent("歌单详情接口", value: "\(KuwoPlaylist.detailNetworkCalls) 次请求")
                Button(copied ? "已复制" : "复制全部") {
                    UIPasteboard.general.string = entries.map(PlaybackTrace.line).joined(separator: "\n")
                    copied = true
                }
                .disabled(entries.isEmpty)
                Button("清空记录", role: .destructive) {
                    PlaybackTrace.shared.clear()
                    entries = []
                }
                .disabled(entries.isEmpty)
            }

            Section("最近记录（新的在上）") {
                if entries.isEmpty {
                    Text("还没有记录。放一首歌、切几次歌，再回来看。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries.reversed()) { entry in
                        Text(PlaybackTrace.line(entry))
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .navigationTitle("播放诊断")
        .navigationBarTitleDisplayMode(.inline)

        .task {
            while !Task.isCancelled {
                entries = PlaybackTrace.shared.snapshot()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }
}

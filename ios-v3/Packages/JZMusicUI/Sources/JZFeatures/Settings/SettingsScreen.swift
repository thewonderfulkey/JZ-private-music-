import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct SettingsScreen: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel
    private let downloads: DownloadModel
    /// M8-6 IMP：歌单组导入入口（设置 → 歌单 → 导入歌单）与「已导入 N 个」副标题的唯一数据投影。
    private let playlistImport: PlaylistImportModel

    @State private var pendingClear: SettingsClearAction?
    @State private var alertTitle = ""
    @State private var showsSaveLocation = false
    @State private var pickFolderAfterSheet = false

    public init(model: SettingsModel,
                diagnostics: PlaybackDiagnosticsModel,
                downloads: DownloadModel,
                playlistImport: PlaylistImportModel) {
        self.model = model
        self.diagnostics = diagnostics
        self.downloads = downloads
        self.playlistImport = playlistImport
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("设置")
                    .font(Typography.pageTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen.settings")
                SettingsAppearanceSection(model: model)
                SettingsPlaySection(model: model, diagnostics: diagnostics)
                SettingsStorageSection(model: model)
                SettingsPlaylistSection(playlistImport: playlistImport)
                SettingsHeartbeatSection(model: model)
                SettingsLyricsSection(model: model) {
                    requestClear(.lyricsCache(count: model.lyricsCacheCount))
                }
                SettingsPlaybackCacheSection(model: model) {
                    requestClear(.playbackCache(count: model.playbackCacheUsage.count))
                }
                SettingsRecognizeSection(model: model)
                SettingsDownloadsSection(model: model, downloads: downloads) {
                    showsSaveLocation = true
                }
                SettingsDataSection(model: model) { action in
                    requestClear(action)
                }
                SettingsAboutSection(model: model, diagnostics: diagnostics)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
        }
        .background(Palette.background.ignoresSafeArea())
        // U70：清空类危险动作 = 系统 .alert（确认键 role: .destructive 自动红字），不再自绘遮罩。
        .alert(alertTitle, isPresented: clearAlertPresented) {
            Button(SettingsClearCopy.cancel, role: .cancel) {
                pendingClear = nil
            }
            Button(SettingsClearCopy.confirm, role: .destructive) {
                if let action = pendingClear { confirm(action) }
            }
        } message: {
            Text(SettingsClearCopy.message)
        }
        .sheet(isPresented: $showsSaveLocation, onDismiss: presentFolderPickerIfNeeded) {
            DownloadSaveLocationSheet(model: downloads) {
                showsSaveLocation = false
            } onPick: {
                pickFolderAfterSheet = true
                showsSaveLocation = false
            }
        }
        .task {
            await model.start()
            await model.refresh()
            await downloads.start()
            // 歌单导入模型幂等启动：设置入口的「已导入 N 个」与导入页共用同一投影（启动任务也会调一次）。
            await playlistImport.start()
        }
    }

    private func requestClear(_ action: SettingsClearAction) {
        alertTitle = action.title
        pendingClear = action
    }

    /// `.alert(isPresented:)` 的双向绑定：外部关（点取消/确认/点外部）时清空 pendingClear。
    private var clearAlertPresented: Binding<Bool> {
        Binding(get: { pendingClear != nil },
                set: { if !$0 { pendingClear = nil } })
    }

    private func confirm(_ action: SettingsClearAction) {
        pendingClear = nil
        Task {
            switch action {
            case .lyricsCache:
                await model.clearLyricsCache()
            case .playbackCache:
                await model.clearPlaybackCache()
            case .searchHistory:
                await model.clearSearchHistory()
            case .recentPlays:
                await model.clearRecentPlays()
            case .recognizeHistory:
                await model.clearRecognizeHistory()
            }
        }
    }

    private func presentFolderPickerIfNeeded() {
        guard pickFolderAfterSheet else { return }
        pickFolderAfterSheet = false
        downloads.isPickingFolder = true
    }
}

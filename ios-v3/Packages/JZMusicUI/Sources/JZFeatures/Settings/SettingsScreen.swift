import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct SettingsScreen: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel
    private let downloads: DownloadModel

    @State private var pendingClear: SettingsClearAction?
    @State private var showsSaveLocation = false
    @State private var pickFolderAfterSheet = false

    public init(model: SettingsModel,
                diagnostics: PlaybackDiagnosticsModel,
                downloads: DownloadModel) {
        self.model = model
        self.diagnostics = diagnostics
        self.downloads = downloads
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("设置")
                    .font(Typography.pageTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("screen.settings")
                SettingsAppearanceSection(model: model)
                SettingsPlaySection(model: model, diagnostics: diagnostics)
                SettingsStorageSection(model: model)
                SettingsPlaylistSection()
                SettingsHeartbeatSection(model: model)
                SettingsLyricsSection(model: model) {
                    pendingClear = .lyricsCache(count: model.lyricsCacheCount)
                }
                SettingsPlaybackCacheSection(model: model) {
                    pendingClear = .playbackCache(count: model.playbackCacheUsage.count)
                }
                SettingsRecognizeSection(model: model)
                SettingsDownloadsSection(model: model, downloads: downloads) {
                    showsSaveLocation = true
                }
                SettingsDataSection(model: model) { action in
                    pendingClear = action
                }
                SettingsAboutSection(model: model, diagnostics: diagnostics)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
        }
        .background(Palette.background.ignoresSafeArea())
        .overlay {
            if let action = pendingClear {
                SettingsConfirmOverlay(title: action.title) {
                    pendingClear = nil
                } onConfirm: {
                    confirm(action)
                }
            }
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
        }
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

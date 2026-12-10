import SwiftUI
import UIKit
import UniformTypeIdentifiers

















struct DownloadsTabView: View {

    @EnvironmentObject private var downloads: DownloadManager
    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router


    @State private var locator = SongLocator()

    @State private var query = ""
    @State private var showDedupeConfirm = false

    @State private var showSongInfoWriteConfirm = false

    @State private var showUnresolved = false

    @State private var showStorageAudit = false

    @State private var deduping = false

    @State private var notice: String?

    @State private var selectMode = false
    @State private var picked: Set<UUID> = []
    @State private var showBatchDeleteConfirm = false

    @State private var editingItem: DownloadItem?



    @State private var tappedID: UUID?
    @State private var tapToken = 0

    @State private var showBatchEdit = false









    @State private var visibleLimit = DownloadListPaging.firstFrame

    @State private var fillScheduled = false

    @State private var armed: Set<UUID> = []

    @State private var pendingArm: Set<UUID> = []
    @State private var armFlushScheduled = false

    @State private var lastAutoLoadAt = Date.distantPast

    private var queryKey: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }










    @State private var appliedQuery = ""

    private var appliedQueryKey: String {
        appliedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    @State private var searchCache = DownloadsSearchCache()





    @State private var artistFilter: String?

    @State private var showArtistPicker = false

    @State private var artistIndex = DownloadsArtistIndex()

    private var artistGroups: [DownloadArtistGroup] {
        artistIndex.groups(items: downloads.items, revision: downloads.revision)
    }


    private var topArtistGroups: [DownloadArtistGroup] {
        Array(artistGroups.prefix(12))
    }



    private var chipGroups: [DownloadArtistGroup] {
        if let artist = artistFilter,
           !topArtistGroups.contains(where: { $0.name == artist }),
           let selected = artistGroups.first(where: { $0.name == artist }) {
            return [selected] + topArtistGroups
        }
        return topArtistGroups
    }


    private var artistTotalCount: Int {
        artistGroups.reduce(0) { $0 + $1.count }
    }

    private var lists: (ongoing: [DownloadItem], finished: [DownloadItem], failed: [DownloadItem]) {
        searchCache.lists(items: downloads.items, revision: downloads.revision,
                           query: appliedQueryKey, artist: artistFilter)
    }

    private var ongoing: [DownloadItem] { lists.ongoing }
    private var finished: [DownloadItem] { lists.finished }
    private var failed: [DownloadItem] { lists.failed }

    private var totalBytes: Int64 {
        downloads.items.reduce(0) { $0 + $1.totalBytes }
    }


    private var songInfoWriteTargets: Int {
        downloads.items.filter { $0.status == .completed && $0.localPath != nil }.count
    }



    private var activeReport: (title: String, message: String)? {
        if let text = downloads.lastFileStateReport { return ("文件对齐检查", text) }
        if let text = downloads.lastSongInfoWriteReport { return ("歌曲信息写回", text) }
        return nil
    }

    private func clearReports() {
        downloads.lastFileStateReport = nil
        downloads.lastSongInfoWriteReport = nil
    }



    private var paged: DownloadPageSlices {
        PerfProbe.pageBody("downloads")
        return DownloadListPaging.slices(ongoing: ongoing, failed: failed, finished: finished,
                                         limit: visibleLimit)
    }

    var body: some View {
        Group {
            if downloads.items.isEmpty {
                empty
            } else {
                list
            }
        }




        .toolbar {
            ToolbarItem(placement: .topBarLeading) { importMenu }
        }




        .sheet(item: $editingItem) { item in

            SongMetadataEditor(item: item, onSaved: { message in flash(message) })
        }

        .sheet(isPresented: $showBatchEdit) {
            BatchMetadataEditor(items: downloads.items.filter { picked.contains($0.id) })
        }
        .alert("导入", isPresented: Binding(
            get: { downloads.lastImportReport != nil },
            set: { if !$0 { downloads.lastImportReport = nil } })) {
            Button("好") { downloads.lastImportReport = nil }
        } message: {
            Text(downloads.lastImportReport ?? "")
        }
        .confirmationDialog("把同一首歌的多条合成一条？（只留音质更好的）",                            isPresented: $showDedupeConfirm, titleVisibility: .visible) {
            Button("整理", role: .destructive) {



                deduping = true
                Task {
                    let r = await downloads.dedupeSameRecording()
                    deduping = false
                    downloads.lastImportReport = r.merged == 0
                        ? "没有需要整理的重复"
                        : "已合并 \(r.merged) 条，释放 "
                          + ByteCountFormatter.string(fromByteCount: r.freedBytes, countStyle: .file)
                }
            }
            Button("取消", role: .cancel) {}
        }


        .confirmationDialog("把现在显示的歌曲信息写进音频文件？",
                            isPresented: $showSongInfoWriteConfirm, titleVisibility: .visible) {
            Button("开始写回") {
                let n = downloads.writeSongInfoToFiles()
                if n == 0 { flash("没有可写回的歌") }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将处理 \(songInfoWriteTargets) 首：歌名 / 歌手 / 专辑 / 时长 / 封面 / 歌词"
                 + "一起写进音频文件本身（别的标签和音频本身一个字节都不动）。"
                 + "文件里已经是这一套的会跳过；没有封面的会顺便补上 Cover 旁车。")
        }
        .confirmationDialog("删除选中的 \(picked.count) 首？",
                            isPresented: $showBatchDeleteConfirm, titleVisibility: .visible) {
            Button("删除（文件一起删掉）", role: .destructive) { deletePicked() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("下载记录和磁盘上的文件都会删掉，删了找不回来。")
        }

        .onChange(of: downloads.items.count) { _, _ in
            picked = BatchSelection.pruning(picked, visible: visibleIDs)
            armed.formIntersection(visibleIDs)
            if downloads.items.isEmpty { selectMode = false }
        }

        .onChange(of: appliedQueryKey) { _, _ in
            visibleLimit = DownloadListPaging.firstFrame
            fillScheduled = false
            scheduleFill()
        }


        .onChange(of: artistFilter) { _, _ in
            picked = BatchSelection.pruning(picked, visible: visibleIDs)
            armed.formIntersection(visibleIDs)
            visibleLimit = DownloadListPaging.firstFrame
            fillScheduled = false
            scheduleFill()
        }


        .onChange(of: downloads.revision) { _, _ in
            if let artist = artistFilter,
               !DownloadArtistFilter.contains(artist, in: downloads.items) {
                artistFilter = nil
            }
        }



        .task(id: query) {
            guard query != appliedQuery else { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            appliedQuery = query
        }




        .onChange(of: visibleLimit) { _, _ in
            armVisibleRows()
        }



        .onChange(of: paged.finished.count) { _, _ in
            armVisibleRows()
        }


        .locateToast(notice)
    }







    private var importMenu: some View {
        Menu {
            Button {
                pickFilesFromMenu()
            } label: {
                Label("导入本地音乐（选择文件）", systemImage: "square.and.arrow.down")
            }
            Button {
                showDedupeConfirm = true
            } label: {
                Label(deduping ? "正在整理重复…" : "整理重复（同曲留最高音质）",
                      systemImage: "rectangle.stack.badge.minus")
            }
            .disabled(deduping)
            Divider()

            Button {
                let n = downloads.scanFileStates()
                flash(n == 0 ? "没有可检查的歌" : "开始检查 \(n) 首…")
            } label: {
                Label("检查文件对齐（封面/标签/歌词）",
                      systemImage: "doc.text.magnifyingglass")
            }
            Divider()


            Button {
                showStorageAudit = true
            } label: {
                Label("存储自检（空间被谁占了）", systemImage: "internaldrive")
            }
            Divider()


            Button {
                showSongInfoWriteConfirm = true
            } label: {
                Label("把歌曲信息写进音频文件（封面/歌名/歌手/专辑）",
                      systemImage: "square.and.arrow.down.on.square")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("导入与整理")
    }


    private func pickFiles() {
        DocumentPickerPresenter.present(onFail: { message in
            flash(message)
        }, onPick: { urls in
            guard !urls.isEmpty else { return }
            flash("已选 \(urls.count) 个文件，开始导入…")
            startImport(urls)
        })
    }


    private func pickFilesFromMenu() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            pickFiles()
        }
    }




    private var empty: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s) {
                EmptyStateView(title: "还没有下载任务",
                               systemImage: "arrow.down.circle",
                               description: "在播放页点「下载」，选一个音质。\n已有的本地音乐也可以导进来。",
                               actionTitle: "导入本地音乐",
                               action: { pickFiles() })
                Text("会打开系统「文件」选择器；也可以点右上角「⋯」从「JZ 音乐」文件夹导入")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Tokens.Spacing.l)
            .padding(.bottom, Tokens.Spacing.xxl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayerClearance() }
    }


    private func flash(_ text: String) {
        notice = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if notice == text { notice = nil }
        }
    }


    @ViewBuilder
    private var importProgressBanner: some View {
        if let p = downloads.importProgress {
            HStack(spacing: Tokens.Spacing.xs) {
                ProgressView().scaleEffect(0.8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.phase == .grabbing
                         ? "正在取回 \(min(p.done + 1, p.total))/\(p.total)"
                         : "正在导入 \(min(p.done + 1, p.total))/\(p.total)")
                        .font(.footnote.weight(.semibold))
                    Text(p.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button("取消") { downloads.cancelImport() }
                    .font(.footnote)
                    .buttonStyle(.press)
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.vertical, Tokens.Spacing.xs)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }



    @ViewBuilder
    private var songInfoWriteBanner: some View {
        if let p = downloads.songInfoWriteProgress {
            writeProgressRow(title: "正在写回歌曲信息", progress: p,
                             onStop: { downloads.cancelSongInfoWrite() })
        } else if let p = downloads.fileStateScanProgress {
            writeProgressRow(title: "正在检查文件对齐", progress: p, onStop: nil)
        }
    }

    private func writeProgressRow(title: String,
                                  progress p: DownloadManager.SongInfoWriteProgress,
                                  onStop: (() -> Void)?) -> some View {
        HStack(spacing: Tokens.Spacing.xs) {
            ProgressView().scaleEffect(0.8)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(title) \(min(p.done + 1, p.total))/\(p.total)")
                    .font(.footnote.weight(.semibold))
                Text(p.name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let onStop {
                Button("停止", action: onStop)
                    .font(.footnote)
                    .buttonStyle(.press)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.xs)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }


    private func startImport(_ urls: [URL]) {
        downloads.importCancelled = false

        Task.detached(priority: .userInitiated) {
            _ = await downloads.importAudioFiles(urls)
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            List {
                header
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                importProgressBanner
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                songInfoWriteBanner
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                if !ongoing.isEmpty {
                    Section {
                        ForEach(paged.ongoing) { item in
                            activeRow(item)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        downloads.cancel(itemID: item.id)
                                    } label: {
                                        Label("取消", systemImage: "xmark.circle")
                                    }



                                    .buttonStyle(.automatic)
                                }
                        }
                    } header: {
                        sectionHeader("正在下载（\(ongoing.count)）")
                    }
                }

                if !paged.failed.isEmpty {
                    Section {
                        ForEach(paged.failed) { item in
                            failedRow(item)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        downloads.remove(itemID: item.id, deleteFile: true)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                    .buttonStyle(.automatic)
                                    Button {
                                        downloads.retry(itemID: item.id, useBackground: true)
                                    } label: {
                                        Label("重试", systemImage: "arrow.clockwise")
                                    }
                                    .tint(Tokens.Palette.vermilion)
                                    .buttonStyle(.automatic)
                                }
                        }
                    } header: {
                        sectionHeader(failedHeaderText)
                    }
                }

                if !paged.finished.isEmpty {
                    Section {
                        ForEach(paged.finished) { item in
                            completedRow(item)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)







                        }
                    } header: {
                        sectionHeader(finishedHeaderText)
                    }
                }



                if artistFilter != nil,
                   paged.ongoing.isEmpty, paged.failed.isEmpty, paged.finished.isEmpty {
                    Text("这位歌手名下已经没有已下载的歌了。点上面的「全部」看整个库。")
                        .font(FontRole.metadata)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .padding(.vertical, Tokens.Spacing.m)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }



                if paged.hasMore {
                    loadMoreRow
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                Color.clear
                    .frame(height: MiniPlayerMetrics.barHeight)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            .onAppear {
                PerfProbe.pageReady("downloads", rows: paged.shown)

                DispatchQueue.main.async { armVisibleRows() }
                scheduleFill()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: listBottomClearance)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }


            .overlay(alignment: .bottom) {
                if batchBarVisible {
                    batchBar
                        .padding(.bottom, CGFloat(MiniPlayerMetrics.batchBarBottomInset(
                            playing: player.hasCurrentSong)))
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(Tokens.Motion.stateChange, value: batchBarVisible)
            .locateToast(locator.toast)

            .alert(activeReport?.title ?? "结果", isPresented: Binding(
                get: { activeReport != nil },
                set: { if !$0 { clearReports() } })) {
                Button("好") { clearReports() }
                if !downloads.lastUnresolved.isEmpty {
                    Button("查看明细（\(downloads.lastUnresolved.count) 首）") {
                        clearReports()

                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showUnresolved = true
                        }
                    }
                }
            } message: {
                Text(activeReport?.message ?? "")
            }

            .sheet(isPresented: $showUnresolved) {
                UnresolvedListSheet()
                    .environmentObject(downloads)
            }

            .sheet(isPresented: $showStorageAudit) {
                StorageAuditSheet()
                    .environmentObject(downloads)
            }

            .sheet(isPresented: $showArtistPicker) {
                ArtistPickerSheet(groups: artistGroups,
                                  total: artistTotalCount,
                                  selected: artistFilter) { name in
                    showArtistPicker = false
                    setArtist(name)
                }
            }



        .searchable(text: $query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜歌名 / 歌手 / 专辑 / 文件名")
            .toolbar {

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selectMode {
                        Button(allSelected ? "取消全选" : "全选") {
                            withAnimation(.easeOut(duration: 0.15)) {
                                picked = BatchSelection.togglingAll(picked: picked,
                                                                    visible: visibleIDs)
                            }
                        }
                        Button("完成") { exitSelectMode() }
                    } else {
                        Button {
                            enterSelectMode()
                        } label: {
                            Image(systemName: "checklist")
                        }
                        .accessibilityLabel("多选")
                        LocateNowPlayingButton {
                            locateNowPlaying(proxy: proxy)
                        }
                    }
                }
            }
        }
    }



    private var failedHeaderText: String {
        let shown = paged.failed.count
        return shown < failed.count ? "失败（\(failed.count) · 已显示 \(shown)）" : "失败（\(failed.count)）"
    }

    private var finishedHeaderText: String {
        let shown = paged.finished.count

        let scope = artistFilter.map { "\($0)" } ?? "已下载"
        return shown < finished.count
            ? "\(scope)（\(finished.count) · 已显示 \(shown)）"
            : "\(scope)（\(finished.count)）"
    }


    private var loadMoreRow: some View {
        VStack(spacing: Tokens.Spacing.xs) {
            Text("已显示 \(paged.shown) / \(paged.total) 首")
                .font(FontRole.metadata)
                .foregroundStyle(.secondary)
            Button {
                loadMore()
            } label: {
                Label("继续加载 \(min(DownloadListPaging.pageStep, paged.hidden)) 首（还有 \(paged.hidden) 首没显示）",
                      systemImage: "arrow.down.circle")
                    .font(FontRole.songSubtitle)
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: Tokens.Spacing.minTapTarget)
                    .background(Capsule().fill(Tokens.Palette.paperElevated))
            }
            .buttonStyle(.press)
            if !appliedQueryKey.isEmpty {
                Text("搜索命中的歌里还有 \(paged.hidden) 首没显示，点上面继续加载")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Spacing.m)
        .onAppear {



            let now = Date()
            guard now.timeIntervalSince(lastAutoLoadAt) > 0.4 else { return }
            lastAutoLoadAt = now
            DispatchQueue.main.async { loadMore() }
        }
    }

    private func loadMore() {
        guard paged.hasMore else { return }
        visibleLimit = DownloadListPaging.nextLimit(visibleLimit, total: paged.total)
        armVisibleRows()
    }












    private func armVisibleRows() {
        let next = armed.union(DownloadListPaging.renderedIDs(ongoing: ongoing, failed: failed,
                                                              finished: finished,
                                                              limit: visibleLimit))
        if next.count != armed.count { armed = next }
    }











    private func armOnAppear(_ id: UUID) {
        guard !armed.contains(id) else { return }
        pendingArm.insert(id)
        guard !armFlushScheduled else { return }
        armFlushScheduled = true
        DispatchQueue.main.async {
            armFlushScheduled = false
            let batch = pendingArm
            pendingArm.removeAll()
            guard !batch.isEmpty else { return }
            armed.formUnion(batch)
        }
    }



    private func scheduleFill() {
        guard !fillScheduled else { return }
        fillScheduled = true
        DispatchQueue.main.async { fillStep() }
    }

    private func fillStep() {
        let target = min(DownloadListPaging.fillTarget, paged.total)
        guard visibleLimit < target, !PerfProbe.hadLongGap else {
            fillScheduled = false
            return
        }
        visibleLimit = DownloadListPaging.nextFillLimit(visibleLimit, target: target)
        armVisibleRows()
        DispatchQueue.main.async { fillStep() }
    }



    private func revealRowForCurrentSong() -> Bool {
        guard let current = player.currentSong, !finished.isEmpty else { return false }
        guard let idx = ListLocate.index(of: current, in: finished.map(\.song)) else { return false }
        if paged.finished.count > idx { return false }

        var limit = visibleLimit
        while limit < paged.total {
            limit = DownloadListPaging.nextLimit(limit, total: paged.total)
            let probe = DownloadListPaging.slices(ongoing: ongoing, failed: failed,
                                                   finished: finished, limit: limit)
            if probe.finished.count > idx { break }
        }
        visibleLimit = limit
        return true
    }











    private func locateNowPlaying(proxy: ScrollViewProxy) {
        guard let current = player.currentSong else {
            locator.notice("还没有在播放的歌")
            return
        }


        if let artist = artistFilter,
           DownloadArtistFilter.artistKey(current.singer) != artist {

            guard ListLocate.index(of: current, in: downloads.completedSongs) != nil else {
                locator.notice("《\(current.name)》不在下载里")
                return
            }
            artistFilter = nil
            DispatchQueue.main.async { self.locateNowPlaying(proxy: proxy) }
            return
        }


        let revealed = revealRowForCurrentSong()
        let scrollToCurrent = {

            let pair = ListLocate.pair(finished)
            locator.locate(current: current,
                           songs: pair.songs,
                           rowIDs: pair.rowIDs,
                           scroll: { id in proxy.scrollTo(id, anchor: .center) })
        }
        if revealed {
            DispatchQueue.main.async(execute: scrollToCurrent)
        } else {
            scrollToCurrent()
        }
    }




    private var visibleIDs: [UUID] { (ongoing + failed + finished).map(\.id) }

    private var allSelected: Bool {
        BatchSelection.isAllSelected(picked: picked, visible: visibleIDs)
    }


    private var batchBarVisible: Bool {
        BatchSelection.isBarVisible(selectMode: selectMode, pickedCount: picked.count)
    }





    private var listBottomClearance: CGFloat {
        let playing = player.hasCurrentSong
        let base = CGFloat(MiniPlayerMetrics.listBottomInset(playing: playing))
        guard batchBarVisible else { return base }
        return max(base,
                   CGFloat(MiniPlayerMetrics.batchBarBottomInset(playing: playing)
                           + MiniPlayerMetrics.batchBarHeight))
    }














    private var batchBar: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text("已选 \(picked.count) 首")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.leading, Tokens.Spacing.xs)
            Spacer(minLength: 0)

            Button {
                showBatchEdit = true
            } label: {
                Label("编辑", systemImage: "pencil")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: Tokens.Spacing.minTapTarget)
            }
            .buttonStyle(.press)
            Button(role: .destructive) {
                showBatchDeleteConfirm = true
            } label: {
                Label("删除", systemImage: "trash")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: Tokens.Spacing.minTapTarget)
                    .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.14)))
            }
            .buttonStyle(.press)
            .padding(.trailing, Tokens.Spacing.xs)
        }


        .frame(maxWidth: .infinity,
               minHeight: CGFloat(MiniPlayerMetrics.batchBarHeight),
               maxHeight: CGFloat(MiniPlayerMetrics.batchBarHeight))
        .background(
            UnevenRoundedRectangle(cornerRadii: .init(topLeading: Tokens.Radius.card,
                                                      bottomLeading: 0,
                                                      bottomTrailing: 0,
                                                      topTrailing: Tokens.Radius.card),
                                   style: .continuous)
                .fill(Tokens.Palette.paperElevated)
        )

        .padding(.horizontal, Tokens.Spacing.xs)
    }

    private func enterSelectMode() {
        withAnimation(.easeOut(duration: 0.15)) {
            selectMode = true
            picked = []
        }
    }

    private func exitSelectMode() {
        withAnimation(.easeOut(duration: 0.15)) {
            selectMode = false
            picked = []
        }
    }


    private func deletePicked() {
        let ids = picked
        guard !ids.isEmpty else { return }
        for id in ids {
            if let item = downloads.items.first(where: { $0.id == id }),
               item.status == .downloading || item.status == .pending {
                downloads.cancel(itemID: id)
            }
            downloads.remove(itemID: id, deleteFile: true)
        }
        picked.removeAll()
        selectMode = false
        flash("已删除 \(ids.count) 首")
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(nil)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.top, Tokens.Spacing.s)
    }



    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(spacing: Tokens.Spacing.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                        .fill(
                            LinearGradient(colors: [Tokens.Palette.vermilion.opacity(0.85),
                                                    Tokens.Palette.vermilion.opacity(0.45)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white)
                }
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("我的下载")
                        .font(.title3.weight(.bold))
                    Text(headerSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    HStack(spacing: Tokens.Spacing.s) {
                        Button {
                            playAll(shuffle: false)
                        } label: {
                            Label("播放全部", systemImage: "play.fill")
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(Capsule().fill(Tokens.Palette.paperElevated))
                                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
                        }
                        .buttonStyle(.press)
                        .disabled(finished.isEmpty)

                        Button {
                            playAll(shuffle: true)
                        } label: {
                            Label("随机", systemImage: "shuffle")
                                .font(.footnote)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(Capsule().fill(Tokens.Palette.paperElevated))
                                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
                        }
                        .buttonStyle(.press)
                        .disabled(finished.isEmpty)
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: Tokens.Spacing.xxs) {
                Image(systemName: "folder")
                    .font(.caption2)
                Text(DownloadLocation.currentPathText)
                    .font(.caption2)
                    .lineLimit(1)
                Text("·")
                    .font(.caption2)
                Text(DownloadPathRules.foldersSummary)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(.tertiary)

            artistFilterBar
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.m)
    }







    private var artistFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.xs) {
                artistChip(name: nil, title: "全部", count: artistTotalCount)
                ForEach(chipGroups) { group in
                    artistChip(name: group.name, title: group.name, count: group.count)
                }
                Button {
                    showArtistPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Text("全部歌手")
                            .font(.footnote)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: Tokens.Spacing.minTapTarget)
                    .background(Capsule().fill(Tokens.Palette.paperElevated))
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
                }
                .buttonStyle(.press)
                .accessibilityLabel("全部歌手，共 \(artistGroups.count) 位")
            }


            .padding(.horizontal, Tokens.Spacing.pageMargin)
        }

        .padding(.horizontal, -Tokens.Spacing.pageMargin)
    }


    private func artistChip(name: String?, title: String, count: Int) -> some View {
        let active = artistFilter == name
        return Button {
            setArtist(name)
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.footnote.weight(active ? .semibold : .regular))
                    .lineLimit(1)
                Text("\(count)")
                    .font(.caption2)
                    .foregroundStyle(active ? Color.white.opacity(0.85) : Color.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: Tokens.Spacing.minTapTarget)
            .background(
                Capsule().fill(active ? Tokens.Palette.vermilion : Tokens.Palette.paperElevated)
            )
            .overlay(
                Capsule().strokeBorder(
                    active ? Color.clear : Color.primary.opacity(0.10), lineWidth: 0.5)
            )

            .animation(.spring(response: 0.28, dampingFraction: 0.86), value: active)
        }
        .buttonStyle(.press)
        .accessibilityLabel(name.map { "\($0)，\(count) 首" } ?? "全部歌手，\(count) 首")
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }






    private func setArtist(_ name: String?) {
        guard artistFilter != name else { return }
        artistFilter = name
        visibleLimit = DownloadListPaging.firstFrame
        fillScheduled = false
        scheduleFill()
    }


    private var headerSummary: String {
        var parts: [String] = []
        if let artistFilter { parts.append(artistFilter) }
        parts.append("\(finished.count) 首")
        let seconds = scopeSeconds
        if seconds > 0 { parts.append(durationText(seconds)) }
        parts.append(sizeText(scopeBytes))
        if paged.hasMore { parts.append("已显示 \(paged.shown)") }
        return parts.joined(separator: " · ")
    }


    private var scopeBytes: Int64 {
        artistFilter == nil ? totalBytes : finished.reduce(0) { $0 + $1.totalBytes }
    }

    private var scopeSeconds: Int {
        finished.reduce(0) { $0 + max(0, $1.song.durationSec) }
    }

    private func durationText(_ seconds: Int) -> String {
        guard seconds > 0 else { return "" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 { return m > 0 ? "\(h) 小时 \(m) 分" : "\(h) 小时" }
        return "\(max(1, m)) 分钟"
    }




    private func showTapFlash(_ id: UUID) {
        tapToken &+= 1
        tappedID = id
        let token = tapToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            if tapToken == token { tappedID = nil }
        }
    }

    private func completedRow(_ item: DownloadItem) -> some View {
        return Button {

            showTapFlash(item.id)
            if selectMode {
                picked = BatchSelection.toggling(picked, item.id)
                return
            }




            let queue = scopeSongs
            RowTap.afterHighlight {
                if let index = queue.firstIndex(where: { $0.id == item.song.id }) {
                    player.play(queue: queue, startAt: index)
                } else {
                    // queue-fallback-ok：这一行可能不在本页当前范围里（下载完成后筛选/排序变了），

                    player.playSingle(item.song)   // queue-fallback-ok
                }
                router.showPlayer = true
            }
        } label: {
            DownloadRow(item: item,



                        isSelected: selectMode ? picked.contains(item.id) : nil)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
        }



        .buttonStyle(.plain)
        .background {
            if tappedID == item.id {
                TapFlashBand().id(tapToken)
            }
        }

        .onAppear { armOnAppear(item.id) }




        .modifier(DownloadRowActions(itemID: item.id, onDelete: { id in
            downloads.remove(itemID: id, deleteFile: true)
        }, onEdit: { id in
            editingItem = downloads.items.first(where: { $0.id == id })
        }))


        .locatedFlash(active: locator.isHighlighted(item.song))
    }



    private func activeRow(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
            rowHeadline(item: item,
                        subtitle: item.status == .pending
                            ? "\(item.quality.displayName) · 等待中"
                            : "\(item.quality.displayName) · \(item.progressText)",
                        tint: .secondary)

            if item.status == .downloading, item.progress < 0.999 {
                ProgressView(value: item.progress)
                    .tint(Tokens.Palette.vermilion)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
        .contentShape(Rectangle())
        .onTapGesture {

            if selectMode { picked = BatchSelection.toggling(picked, item.id) }
        }
    }



    private func failedRow(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
            rowHeadline(item: item,
                        subtitle: "\(item.quality.displayName) · 失败",
                        tint: .orange)
            if let note = item.errorMessage, !note.isEmpty {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(3)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        }
        .padding(.vertical, Tokens.Spacing.xs)
        .contentShape(Rectangle())
        .onTapGesture {
            if selectMode { picked = BatchSelection.toggling(picked, item.id) }
        }
    }


    private func rowHeadline(item: DownloadItem, subtitle: String, tint: Color) -> some View {
        HStack(spacing: Tokens.Spacing.s) {
            if selectMode {
                Image(systemName: picked.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(picked.contains(item.id)
                                     ? Tokens.Palette.vermilion : Color.secondary.opacity(0.5))
                    .accessibilityHidden(true)
            }
            SongArtwork(song: item.song)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.song.name)
                    .font(FontRole.songTitle)
                    .lineLimit(1)
                Text(subtitle)
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
            Spacer(minLength: Tokens.Spacing.xs)
            Text(item.song.singer)
                .font(FontRole.metadata)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }













    private var scopeSongs: [Song] {
        let completed = downloads.items.filter { $0.status == .completed }
        let scoped = DownloadArtistFilter.filter(completed, artist: artistFilter)
        return DownloadItem.newestFirst(scoped).map(\.song)
    }

    private func playAll(shuffle: Bool) {
        let songs = scopeSongs
        guard !songs.isEmpty else { return }
        if shuffle {

            player.replaceQueue(songs, shuffle: true)
            return
        }
        player.play(queue: songs, startAt: 0)
        router.showPlayer = true
    }

    private func sizeText(_ bytes: Int64) -> String {
        ByteText.human(bytes)
    }
}













private struct DownloadRow: View {

    let item: DownloadItem
    let isSelected: Bool?









    private var displayDurationText: String {
        item.song.durationText
    }

    private var artistLine: String {
        let singer = item.song.singer.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = item.song.album.trimmingCharacters(in: .whitespacesAndNewlines)
        if singer.isEmpty && album.isEmpty { return "未知歌手" }
        if album.isEmpty { return singer }
        if singer.isEmpty { return album }
        return "\(singer) · \(album)"
    }


    private var measuredKbps: Int64 {
        let dur = item.song.durationSec
        guard dur > 0, item.totalBytes > 0 else { return 0 }
        return item.totalBytes * 8 / Int64(dur) / 1000
    }


    private var qualityLine: String {
        let head = item.origin == "import" ? "本地 · " : ""


        return "\(head)\(item.quality.labeled(kbps: measuredKbps)) · \(item.sizeText)"
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(isSelected
                                     ? Tokens.Palette.vermilion : Color.secondary.opacity(0.5))
                    .accessibilityHidden(true)
            }

            SongArtwork(song: item.song, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.song.name)
                    .font(FontRole.songTitle)
                    .lineLimit(1)
                Text(artistLine)
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }



            .layoutPriority(1)

            Spacer(minLength: Tokens.Spacing.xs)

            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 3) {

                    if let state = item.fileState {
                        FileStateDot(state: state)
                    }


                    Text(displayDurationText)
                        .font(FontRole.metadata)
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .frame(minWidth: 36, alignment: .trailing)
                }
                Text(qualityLine)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }

        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.vertical, Tokens.Spacing.xxs)
        .padding(.horizontal, Tokens.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .onAppear { PerfProbe.firstRow("downloads") }
    }
}



private struct UnresolvedListSheet: View {

    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(downloads.lastUnresolved) { issue in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(issue.name)
                                .font(FontRole.songTitle)
                                .lineLimit(1)
                            Text(issue.reason.isEmpty ? "没对齐" : issue.reason)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .lineLimit(2)
                            Text(issue.fields)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .textSelection(.enabled)
                        }
                    }
                } footer: {
                    Text("「只重跑这些」只动上面 \(downloads.lastUnresolved.count) 首，不碰其它歌。"
                         + "字段明细里 ok=一致 · differs=旧值 · missing=没写进去 · empty=本来就没有。")
                }
            }
            .navigationTitle("未对齐 \(downloads.lastUnresolved.count) 首")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        copyAll()
                    } label: {
                        Label(copied ? "已复制" : "复制",
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    Button("只重跑这些") {
                        _ = downloads.retryUnresolvedSongInfo()
                        dismiss()
                    }
                }
            }
        }
    }

    private func copyAll() {
        let text = downloads.lastUnresolved
            .map { "\($0.name)\t\($0.reason)\t\($0.fields)" }
            .joined(separator: "\n")
        UIPasteboard.general.string = text
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}






private struct FileStateDot: View {
    let state: SongFileState

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .accessibilityLabel(DownloadCompanion.FileTruth.label(state))
    }

    private var color: Color {
        switch state {
        case .inSync: return Color.green.opacity(0.85)
        case .sidecarOnly: return Color.secondary.opacity(0.55)
        case .missing: return Color.orange.opacity(0.9)
        case .unsupported: return Color.secondary.opacity(0.25)
        case .fileMissing: return Color.red.opacity(0.85)
        }
    }
}
























final class DownloadsSearchCache {

    private var cacheKey = ""
    private var ongoingItems: [DownloadItem] = []
    private var finishedItems: [DownloadItem] = []
    private var failedItems: [DownloadItem] = []

    private var blobs: [UUID: (signature: String, blob: String)] = [:]


    private var artistKeys: [UUID: (signature: String, key: String)] = [:]

    func lists(items: [DownloadItem], revision: Int, query: String, artist: String? = nil)
        -> (ongoing: [DownloadItem], finished: [DownloadItem], failed: [DownloadItem]) {
        let key = "\(revision)|\(query)|\(artist ?? "")"
        let q = query.isEmpty ? "" : LibrarySearch.key(query)
        if key == cacheKey {




            return (liveOngoing(items, key: q, artist: artist), finishedItems, failedItems)
        }
        var ongoing: [DownloadItem] = []
        var finished: [DownloadItem] = []
        var failed: [DownloadItem] = []
        ongoing.reserveCapacity(8)
        finished.reserveCapacity(items.count)
        failed.reserveCapacity(8)
        for item in items {

            if let artist, artistKey(for: item) != artist { continue }
            if !q.isEmpty, !LibrarySearch.matches(blob: blob(for: item), key: q) { continue }
            switch item.status {
            case .downloading, .pending: ongoing.append(item)
            case .completed: finished.append(item)
            case .failed, .cancelled: failed.append(item)
            }
        }
        cacheKey = key
        ongoingItems = ongoing

        finishedItems = DownloadItem.newestFirst(finished)
        failedItems = DownloadItem.newestFirst(failed)
        return (ongoingItems, finishedItems, failedItems)
    }


    private func liveOngoing(_ items: [DownloadItem], key: String, artist: String?)
        -> [DownloadItem] {
        var out: [DownloadItem] = []
        for item in items {
            switch item.status {
            case .downloading, .pending: break
            default: continue
            }
            if let artist, artistKey(for: item) != artist { continue }
            if !key.isEmpty, !LibrarySearch.matches(blob: blob(for: item), key: key) { continue }
            out.append(item)
        }
        return out
    }


    func blob(for item: DownloadItem) -> String {
        let signature = item.fileName + "\u{1}" + item.song.name + "\u{1}"
            + item.song.singer + "\u{1}" + item.song.album
        if let hit = blobs[item.id], hit.signature == signature { return hit.blob }
        let blob = LibrarySearch.blob(song: item.song, fileName: item.fileName)
        blobs[item.id] = (signature, blob)
        return blob
    }


    func artistKey(for item: DownloadItem) -> String {
        let signature = item.song.singer
        if let hit = artistKeys[item.id], hit.signature == signature { return hit.key }
        let key = DownloadArtistFilter.artistKey(item.song.singer)
        artistKeys[item.id] = (signature, key)
        return key
    }
}








final class DownloadsArtistIndex {

    private var cachedRevision = -1
    private var cached: [DownloadArtistGroup] = []

    func groups(items: [DownloadItem], revision: Int) -> [DownloadArtistGroup] {
        if revision == cachedRevision { return cached }
        cached = DownloadArtistFilter.groups(items)
        cachedRevision = revision
        return cached
    }
}




private struct ArtistPickerSheet: View {

    let groups: [DownloadArtistGroup]
    let total: Int
    let selected: String?
    let onPick: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matched: [DownloadArtistGroup] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return groups }
        let key = LibrarySearch.key(q)
        return groups.filter { LibrarySearch.key($0.name).contains(key) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(name: nil, title: "全部歌手", count: total)
                }
                Section("歌手（\(groups.count) 位）") {
                    ForEach(matched) { group in
                        row(name: group.name, title: group.name,
                            count: group.count, seconds: group.seconds)
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: "搜歌手名")
            .navigationTitle("按歌手筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func row(name: String?, title: String, count: Int, seconds: Int = 0) -> some View {
        Button {
            onPick(name)
            dismiss()
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .lineLimit(1)
                    if seconds > 0 {
                        Text(ArtistPickerSheet.durationText(seconds))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Text("\(count) 首")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if selected == name {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(seconds > 0
            ? "\(title)，\(count) 首，\(ArtistPickerSheet.durationText(seconds))"
            : "\(title)，\(count) 首")
    }

    private static func durationText(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        if h > 0 { return m > 0 ? "\(h) 小时 \(m) 分" : "\(h) 小时" }
        return "\(max(1, m)) 分钟"
    }
}

private struct DownloadRowActions: ViewModifier {

    let itemID: UUID
    let onDelete: (UUID) -> Void

    let onEdit: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                ForEach(DownloadRowSwipe.trailingOrder, id: \.self) { action in
                    switch action {
                    case .delete:
                        Button(role: .destructive) {
                            onDelete(itemID)
                        } label: {
                            Label(action.title, systemImage: action.symbol)
                        }


                        .buttonStyle(.automatic)
                    case .edit:
                        Button {
                            onEdit(itemID)
                        } label: {
                            Label(action.title, systemImage: action.symbol)
                        }

                        .tint(Color.gray)
                        .buttonStyle(.automatic)
                    }
                }
            }
    }
}













struct ImportBrowserView: View {


    let onImport: ([URL]) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var folder = DownloadLocation.documentsDirectory()
    @State private var entries: [Entry] = []
    @State private var selected: Set<String> = []
    @State private var hint: String?

    @State private var scanning = false

    @State private var scanToken = UUID()

    private let root = DownloadLocation.documentsDirectory()

    struct Entry: Identifiable {
        let url: URL
        let kind: ImportRules.BrowserKind

        let sizeBytes: Int64
        var id: String { url.path }
        var isFolder: Bool { kind == .folder }
    }

    var body: some View {
        NavigationStack {
            List {

                if let hint {
                    Section {
                        Text(hint)
                            .font(.footnote)
                            .foregroundStyle(Tokens.Palette.vermilion)
                    }
                }






                Section {
                    Button {
                        openSystemPicker()
                    } label: {
                        HStack(spacing: Tokens.Spacing.xs) {
                            Image(systemName: "square.and.arrow.down.on.square")
                            Text("选择文件导入")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets(top: Tokens.Spacing.xs,
                                              leading: Tokens.Spacing.pageMargin,
                                              bottom: Tokens.Spacing.xs,
                                              trailing: Tokens.Spacing.pageMargin))
                    .listRowBackground(Color.clear)
                    Text("点「打开」后如果像没反应，多半是系统在把文件复制进来（大文件要等几秒，选得多会更久）。选了就等它一下，别反复点。\n一次选 150 首以内最稳：iOS 只保证选择器的临时副本约 1 分钟可用，选太多会被系统清掉一半。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("从「文件」里选（推荐这条）")
                }


                Section {
                    Text("系统选择器那次没成的话：先把歌放进「文件 › JZ 音乐」，这里会直接列出来，勾选后导入。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        openFilesApp()
                    } label: {
                        Label("打开「文件」App（去放歌）", systemImage: "folder")
                    }
                    HStack(spacing: Tokens.Spacing.s) {
                        Button {
                            reload()
                        } label: {
                            Label(scanning ? "正在读取…" : "刷新", systemImage: "arrow.clockwise")
                        }
                        .disabled(scanning)
                        Spacer(minLength: 0)
                        if !audioEntries.isEmpty {
                            Button("全选本页 \(audioEntries.count) 首") {
                                selected = Set(audioEntries.map { $0.url.path })
                            }
                            .font(.footnote)
                        }
                    }
                    Button {
                        scanWholeContainer()
                    } label: {
                        Label("扫描整个「JZ 音乐」并导入", systemImage: "wand.and.stars")
                    }
                } header: {
                    Text("或者从「JZ 音乐」文件夹导入")
                } footer: {
                    Text("列表里只列能播的音频（mp3 / m4a / flac / wav / aiff…），图片、歌词、压缩包不会被选进来；ape / wma / ogg 这种 iOS 放不了的会灰掉并写明原因。同一个文件（字节一样）和同一首歌（同一条录音）会自动跳过，不会重复占地方。")
                }

                Section {
                    if folder.path != root.path {
                        Button {
                            goUp()
                        } label: {
                            Label("上一级", systemImage: "chevron.up")
                        }
                    }
                    if entries.isEmpty {
                        Text(scanning ? "正在读取这个文件夹…"
                                      : "这个文件夹里没有可导入的音频文件。用上面的「打开「文件」App」把歌放进 JZ 音乐，再点「刷新」。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(entries) { entry in
                        row(entry)
                    }
                } header: {
                    Text(pathText)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("导入本地音乐")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(importTitle) { runImport() }
                        .disabled(selectedAudioURLs.isEmpty)
                }
            }
            .task { reload() }
        }
    }



    private var audioEntries: [Entry] { entries.filter { $0.kind == .audio } }

    private var selectedAudioURLs: [URL] {
        entries.filter { $0.kind == .audio && selected.contains($0.url.path) }.map(\.url)
    }

    private var importTitle: String {
        let n = selectedAudioURLs.count
        return n == 0 ? "导入" : "导入（\(n)）"
    }


    private var pathText: String {
        let base = "文件 › JZ 音乐"
        guard folder.path != root.path, folder.path.hasPrefix(root.path) else { return base }
        let rel = String(folder.path.dropFirst(root.path.count))
        let parts = rel.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        return ([base] + parts).joined(separator: " › ")
    }

    private func row(_ entry: Entry) -> some View {
        Button {
            switch entry.kind {
            case .folder:
                folder = entry.url
                selected.removeAll()
                hint = nil
                reload()
            case .audio:
                toggle(entry.url)
            case .unsupported:
                hint = "《\(entry.url.lastPathComponent)》iOS 放不了这种格式，导进来也播不出声，所以没让选。"
            case .other:
                break
            }
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Image(systemName: iconName(for: entry))
                    .frame(width: 22)
                    .foregroundStyle(entry.kind == .unsupported
                                     ? Color.secondary
                                     : (entry.isFolder ? Tokens.Palette.vermilion : Color.secondary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.url.lastPathComponent)
                        .font(.body)
                        .lineLimit(2)
                        .foregroundStyle(entry.kind == .unsupported ? Color.secondary : Color.primary)
                    Text(subtitle(for: entry))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: Tokens.Spacing.xs)
                if entry.isFolder {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else if entry.kind == .audio {
                    Image(systemName: selected.contains(entry.url.path)
                          ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected.contains(entry.url.path)
                                         ? Tokens.Palette.vermilion : Color.secondary.opacity(0.4))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func iconName(for entry: Entry) -> String {
        switch entry.kind {
        case .folder: return "folder"
        case .audio: return "music.note"
        case .unsupported: return "exclamationmark.triangle"
        case .other: return "doc"
        }
    }

    private func subtitle(for entry: Entry) -> String {
        switch entry.kind {
        case .folder:
            return "文件夹"
        case .audio:
            let ext = entry.url.pathExtension.uppercased()
            let size = ImportRules.browserSizeText(entry.sizeBytes)
            return size.isEmpty ? ext : "\(ext) · \(size)"
        case .unsupported:
            return "iOS 不支持这种格式（\(entry.url.pathExtension.uppercased())）"
        case .other:
            return ""
        }
    }




    private func reload() {
        let dir = folder
        let token = UUID()
        let label = pathText
        scanToken = token
        scanning = true
        Task.detached(priority: .userInitiated) {
            let list = Self.scan(dir)
            await MainActor.run {
                guard scanToken == token else { return }
                entries = list
                selected = selected.intersection(Set(list.map { $0.url.path }))
                scanning = false
                CrashReporter.logImport("browser: \(label) → \(list.count) 个条目")
            }
        }
    }


    private static func scan(_ dir: URL) -> [Entry] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
        var list: [Entry] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: keys)
            let isDir = values?.isDirectory ?? false
            let kind = ImportRules.browserKind(name: url.lastPathComponent, isDirectory: isDir)
            guard kind != .other else { continue }
            let size = Int64(values?.fileSize ?? 0)
            list.append(Entry(url: url, kind: kind, sizeBytes: size))
        }
        list.sort {
            ImportRules.browserComesBefore($0.url.lastPathComponent, $0.isFolder,
                                           $1.url.lastPathComponent, $1.isFolder)
        }
        return list
    }

    private func toggle(_ url: URL) {
        if selected.contains(url.path) {
            selected.remove(url.path)
        } else {
            selected.insert(url.path)
        }
    }

    private func goUp() {
        guard folder.path != root.path else { return }
        folder = folder.deletingLastPathComponent()
        selected.removeAll()
        hint = nil
        reload()
    }

    private func runImport() {
        let urls = selectedAudioURLs
        guard !urls.isEmpty else { return }
        CrashReporter.logImport("browser: 勾选 \(urls.count) 首 → 交给导入流程")
        dismiss()
        onImport(urls)
    }


    private func scanWholeContainer() {
        hint = "正在扫描「JZ 音乐」…"
        Task.detached(priority: .userInitiated) {
            let files = DownloadManager.audioFilesInDocuments()
            await MainActor.run {
                guard !files.isEmpty else {
                    hint = "「JZ 音乐」里没找到能导入的音频。先把歌放进这个文件夹（用「文件」App 或 LocalSend），再回来点这一项。"
                    return
                }
                CrashReporter.logImport("browser: 全容器 \(files.count) 首 → 交给导入流程")
                hint = nil
                dismiss()
                onImport(files)
            }
        }
    }


    private func openFilesApp() {
        guard let url = URL(string: "shareddocuments://") else { return }
        UIApplication.shared.open(url, options: [:]) { ok in
            CrashReporter.logImport("browser: 打开「文件」App → \(ok ? "成功" : "失败")")
        }
    }

    private func openSystemPicker() {
        CrashReporter.logImport("picker: 用户点了「选择文件导入」")
        DocumentPickerPresenter.present(onFail: { message in
            hint = message
        }, onPick: { urls in
            guard !urls.isEmpty else { return }
            CrashReporter.logImport("picker: 收到 \(urls.count) 个 → 交给导入流程")
            dismiss()
            onImport(urls)
        })
    }
}






final class DocumentPickerPresenter: NSObject, UIDocumentPickerDelegate {


    private static var alive: DocumentPickerPresenter?

    private var onPick: (([URL]) -> Void)?
    private var onFail: ((String) -> Void)?

    static func present(onFail: @escaping (String) -> Void = { _ in },
                        onPick: @escaping ([URL]) -> Void) {
        CrashReporter.logImport("picker: 请求打开系统选择器")
        guard let host = topViewController() else {
            CrashReporter.logImport("picker: 找不到可用的顶层 VC → 放弃")
            onFail("系统选择器打不开（找不到窗口）。请用上面的文件夹列表导入。")
            return
        }
        CrashReporter.logImport("picker: 顶层 VC = \(type(of: host))")

        let presenter = DocumentPickerPresenter()
        presenter.onPick = onPick
        presenter.onFail = onFail
        alive = presenter




        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item],
                                                    asCopy: true)
        picker.allowsMultipleSelection = true
        picker.shouldShowFileExtensions = true
        picker.delegate = presenter

        func giveUp(_ message: String) {
            CrashReporter.logImport("picker: 放弃 · \(message)")
            DocumentPickerPresenter.alive = nil
            onFail(message)
        }

        func attempt(_ triesLeft: Int) {
            if let busy = host.presentedViewController {
                guard triesLeft > 0 else {
                    giveUp("刚才有别的弹层压着（\(type(of: busy))），系统选择器没弹出来。请重试，或用上面的文件夹列表导入。")
                    return
                }
                CrashReporter.logImport("picker: 顶层被占用（\(type(of: busy))），0.3s 后重试")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { attempt(triesLeft - 1) }
                return
            }
            host.present(picker, animated: true) {
                CrashReporter.logImport("picker: 已呈现（等系统回调）")
            }
        }
        attempt(3)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController,
                        didPickDocumentsAt urls: [URL]) {
        let names = urls.prefix(3).map(\.lastPathComponent).joined(separator: "、")
        CrashReporter.logImport("picker: 回调 \(urls.count) 个 → \(names)")
        let callback = onPick
        releaseSelf()
        controller.dismiss(animated: true) { callback?(urls) }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        CrashReporter.logImport("picker: 用户取消")
        releaseSelf()
    }

    private func releaseSelf() {
        onPick = nil
        onFail = nil
        if DocumentPickerPresenter.alive === self { DocumentPickerPresenter.alive = nil }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

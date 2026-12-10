import SwiftUI











struct RecognizeView: View {

    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router

    enum Phase: Equatable {
        case idle
        case listening
        case recognizing
        case result
        case noMatch
        case failed(String)
    }

    @State private var phase: Phase = .idle
    @State private var remaining = 12
    @State private var level: Float = 0

    @State private var recognized: RecognizeCandidate?
    @State private var resolved: Song?
    @State private var versions: [Song] = []

    @State private var originalVersionID: String?



    @State private var consensusOriginal: String?
    @State private var isResolvingVersions = false

    @State private var task: Task<Void, Never>?
    @State private var capture = AudioCapture()

    @State private var channelError: String?


    private let earlySeconds = 6

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.l) {

                RecognizeStage(phase: phase,
                               level: level,
                               remaining: remaining,
                               totalSeconds: settings.recognizeSeconds,
                               onTap: handleMicTap)
                phaseText
                resultSlot
                recentSection

                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.m)
            .readableWidth()
        }
        .scrollIndicators(.hidden)

        .background(
            FingerprintHostView()
                .frame(width: 1, height: 1)
                .opacity(0.01)
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach([12, 15, 20], id: \.self) { seconds in
                        Button {
                            settings.recognizeSeconds = seconds
                        } label: {
                            if settings.recognizeSeconds == seconds {
                                Label("听 \(seconds) 秒", systemImage: "checkmark")
                            } else {
                                Text("听 \(seconds) 秒")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text("听 \(settings.recognizeSeconds) 秒")
                            .font(.footnote)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                }
                .disabled(phase == .listening || phase == .recognizing)
            }
        }
        .onDisappear { cancelListen() }


        .onChange(of: router.tab) { _, newTab in
            guard newTab != .recognize else { return }
            if phase == .listening || phase == .recognizing {
                cancelListen()
            }
        }

        .onChange(of: router.showPlayer) { _, showing in
            guard showing else { return }
            if phase == .listening || phase == .recognizing {
                cancelListen()
            }
        }

        .onChange(of: router.pendingRecognize) { _, value in
            guard value else { return }
            router.pendingRecognize = false
            if phase != .listening, phase != .recognizing { startListen() }
        }
        .task {
            if router.pendingRecognize {
                router.pendingRecognize = false
                startListen()
            }
        }
    }






    @ViewBuilder
    private var phaseText: some View {
        VStack(spacing: Tokens.Spacing.xxs) {
            switch phase {
            case .idle:
                phaseMessage(title: "点一下麦克风，开始听",
                             detail: "手机外放，或靠近正在外放的音箱；戴耳机时麦克风听不到")
            case .listening:
                phaseMessage(title: "正在聆听…",
                             detail: "还能听 \(remaining) 秒 · 再点一下可取消 · 手机外放，别锁屏/别切走")
            case .recognizing:
                phaseMessage(title: "正在辨认…", detail: "比对曲库中")
            case .result:
                phaseMessage(title: "听出来了", detail: nil)
            case .noMatch:
                retryMessage(title: "这次没听出来",
                             detail: "确认声源还在放、手机是外放（没戴耳机）、音量别太小",
                             actionTitle: "再听一次")
            case .failed(let message):
                retryMessage(title: "识别没成功",
                             detail: message,
                             actionTitle: "再试一次")
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Tokens.Motion.textSwap, value: phase)
    }

    private func phaseMessage(title: String, detail: String?) -> some View {
        VStack(spacing: Tokens.Spacing.xxs) {
            Text(title)
                .font(.title3)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.Spacing.l)
            }
        }
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)),
                                removal: .opacity))
    }

    private func retryMessage(title: String, detail: String, actionTitle: String) -> some View {
        VStack(spacing: Tokens.Spacing.xxs) {
            Text(title)
                .font(.title3)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Tokens.Spacing.l)
            Button(actionTitle) { handleMicTap() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.press)
                .padding(.top, Tokens.Spacing.xs)
        }
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)),
                                removal: .opacity))
    }






    @ViewBuilder
    private var resultSlot: some View {
        Group {
            if phase == .result {
                resultSection
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Tokens.Motion.resultIn, value: phase)
    }

    @ViewBuilder
    private var resultSection: some View {
        VStack(spacing: Tokens.Spacing.m) {
            if let recognized {
                VStack(spacing: Tokens.Spacing.xs) {
                    HStack(spacing: Tokens.Spacing.s) {
                        if let resolved {
                            SongArtwork(song: resolved, size: 64, radius: Tokens.Radius.artworkSmall)
                        } else {
                            RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall, style: .continuous)
                                .fill(Tokens.Palette.paperElevated)
                                .frame(width: 64, height: 64)
                                .overlay(Image(systemName: "music.note").foregroundStyle(.tertiary))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(cardTitle)
                                    .font(.headline)
                                    .lineLimit(2)
                                    .layoutPriority(1)
                                if let mainBadge {
                                    Text(mainBadge)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Tokens.Palette.vermilion)
                                        .fixedSize()
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .overlay(Capsule().strokeBorder(Tokens.Palette.vermilion.opacity(0.5),
                                                                        lineWidth: 0.5))
                                        .transition(.opacity)
                                }
                            }
                            .animation(Tokens.Motion.stateChange, value: mainBadge)
                            Text(cardArtist.isEmpty ? "未知歌手" : cardArtist)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if !cardAlbum.isEmpty {
                                Text(cardAlbum)
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: Tokens.Spacing.xs)

                        if isResolvingVersions {
                            ProgressView().controlSize(.small)
                        } else if let resolved {
                            Button {

                                play(resolved, in: versions)
                            } label: {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(Tokens.Palette.vermilion)
                            }
                            .buttonStyle(.press)
                            .accessibilityLabel("播放这首歌")
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.pageMargin)

                    HStack(spacing: 4) {
                        Text(scoreNote)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Spacer()
                    }
                    .padding(.horizontal, Tokens.Spacing.pageMargin)

                    if resolved == nil {
                        HStack(spacing: 4) {
                            Text("找不到同一版本，试试其他版本")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Spacer()
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                    }
                }
                .accessibilityElement(children: .combine)
            }

            if !versions.isEmpty {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("其他版本")
                            .font(FontRole.sectionTitle)
                        Spacer()
                        Text("\(versions.count) 个")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, Tokens.Spacing.pageMargin)

                    VStack(spacing: 0) {
                        ForEach(versions) { song in
                            Button {
                                RowTapFlash.shared.flash(song.id)
                                play(song, in: versions)
                            } label: {
                                versionRow(song)
                            }
                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                            .buttonStyle(.plain)
                            .tapFlashRow(song.id)
                        }
                    }
                }
            }
        }
    }

    private var scoreNote: String {
        guard let recognized else { return "" }
        var parts: [String] = []
        parts.append("识别依据：\(channelName(recognized.source))")
        if recognized.isOriginal == 1 { parts.append("通道标为原唱") }
        if recognized.isOriginal == 2 { parts.append("通道标为翻唱/他人版本") }
        if recognized.isOriginal == 4 { parts.append("原唱但非该录音室版本") }
        if recognized.durationSec > 0 { parts.append("时长 \(recognized.durationSec)s") }


        if resolved != nil, candidateMatchesResolved { parts.append("与候选同歌手同长") }
        return parts.joined(separator: " · ")
    }






    private var candidateMatchesResolved: Bool {
        guard let recognized, let resolved else { return false }
        return StudioPick.isOriginalRecording(resolved,
                                              title: recognized.title,
                                              artist: recognized.artist,
                                              durationSec: recognized.durationSec)
    }



    private var cardTitle: String { resolved?.name ?? recognized?.title ?? "" }
    private var cardArtist: String { resolved?.singer ?? recognized?.artist ?? "" }
    private var cardAlbum: String { resolved?.album ?? recognized?.album ?? "" }









    private var mainBadge: String? {
        guard let recognized else { return nil }



        let original = OriginalRules.effectiveOriginal(resolved?.original,
                                                       consensusArtist: consensusOriginal)
        return OriginalRules.recognizeBadge(
            original: original,
            channelSaysCover: recognized.isOriginal == 2,
            candidateLooksVariant: StudioPick.isCoverLike(title: recognized.title,
                                                          album: recognized.album))
    }

    private func channelName(_ source: String) -> String {
        switch source {
        case RecognizeScore.sourceKugou: return "酷狗"
        case RecognizeScore.sourceNetease: return "网易"
        default: return "指纹通道"
        }
    }





    private func versionRow(_ song: Song) -> some View {
        let isOriginal = song.id == originalVersionID
        let badge = isOriginal ? (OriginalRules.badgeText(song) ?? "原唱") : nil
        return HStack(spacing: Tokens.Spacing.s) {
            SongArtwork(song: song, size: 44, radius: Tokens.Radius.artworkSmall)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.name)
                    .font(FontRole.songTitle)
                    .lineLimit(1)
                Text(song.album.isEmpty ? song.singer : "\(song.singer) · \(song.album)")
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Tokens.Spacing.xs)
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Tokens.Palette.vermilion)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(Tokens.Palette.vermilion.opacity(0.5), lineWidth: 0.5))
            }
            Text(song.durationText)
                .font(FontRole.metadata)
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: Tokens.Size.songRowHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(song.name)，\(song.singer)\(badge.map { "，\($0)" } ?? "")")
    }










    private func play(_ song: Song, in list: [Song]) {


        library.recordPlayed(song)
        let scope = QueueScope.pair(list, tapped: song)
        RowTap.afterHighlight {
            player.play(queue: scope.songs, startAt: scope.index)
            router.showPlayer = true
        }
    }



    private var recentSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            SectionHeader(title: "最近识过")
            if library.recognizeHistory.isEmpty {
                VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                    Text("第一次用？")
                        .font(.footnote.weight(.semibold))
                    ForEach(["外放不用开到最大，正常音量就够",
                             "一米内，别用手挡住麦克风",
                             "环境太吵就换个地方"], id: \.self) { tip in
                        Text("· \(tip)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)
            } else {
                VStack(spacing: 0) {
                    ForEach(library.recognizeHistory.prefix(10)) { song in



                        Button {
                            RowTapFlash.shared.flash(song.id)

                            play(song, in: Array(library.recognizeHistory.prefix(10)))
                        } label: {
                            SongRow(song: song)
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .buttonStyle(.plain)
                        .tapFlashRow(song.id)
                        .accessibilityHint("轻点播放这首歌")
                    }
                }
            }
        }
    }



    private func handleMicTap() {
        switch phase {
        case .listening, .recognizing:
            cancelListen()
        case .idle, .noMatch, .failed, .result:
            startListen()
        }
    }

    private func startListen() {
        task?.cancel()
        recognized = nil
        resolved = nil
        versions = []
        originalVersionID = nil
        consensusOriginal = nil
        remaining = settings.recognizeSeconds
        task = Task { await listen() }
    }

    private func cancelListen() {
        task?.cancel()
        task = nil



        if capture.isRunning { capture.cancel() }
        phase = .idle
        remaining = settings.recognizeSeconds
        level = 0
    }

    private func listen() async {

        let granted = await capture.requestPermission()
        guard granted else {
            phase = .failed("没有麦克风权限。到「设置 → JZ 音乐 → 麦克风」里打开再试。")
            return
        }
        if Task.isCancelled { return }



        if player.isPlaying {
            player.toggle()
        }

        capture.onLevel = { value in


            let boosted = Float(min(max(Double(value) * 5.5, 0), 1))
            level = level * 0.55 + boosted * 0.45
        }
        do {
            try capture.start()
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }

        phase = .listening
        remaining = settings.recognizeSeconds

        var tick = 0
        var earlyTried = false
        while tick < settings.recognizeSeconds {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if Task.isCancelled { return }
            tick += 1
            remaining = max(0, settings.recognizeSeconds - tick)


            if !earlyTried, tick >= earlySeconds {
                earlyTried = true
                let snapshot = capture.snapshot()
                if await earlyHit(pcm: snapshot.pcm) {
                    capture.stop()
                    return
                }
            }
        }

        let final = capture.stop()
        phase = .recognizing

        if final.pcm.count < 8_000 * 2 {
            phase = .failed("麦克风没采到声音（可能是被别的 App 占着），再试一次。")
            return
        }
        if final.peak < 0.008 {
            phase = .failed("几乎没听到声音。确认声源还在放、手机是外放（没戴耳机）、音量别太小。")
            return
        }
        await recognizeChannels(pcm: final.pcm)
    }


    private func earlyHit(pcm: Data) async -> Bool {
        guard pcm.count >= 8_000 * 2 else { return false }
        guard let hits = try? await KugouRecognizer.recognize(pcm: pcm),
              !hits.isEmpty else { return false }
        phase = .result

        await resolveVersions(hits)
        return true
    }






    private func recognizeChannels(pcm: Data) async {
        let kugou = await kugouHits(pcm: pcm)
        let netease = kugou.isEmpty ? await neteaseHits(pcm: pcm) : []
        let candidates = RecognizeScore.ordered(kugou: kugou, netease: netease)
        guard !candidates.isEmpty else {
            if let channelError {
                phase = .failed(channelError)
            } else {
                phase = .noMatch
            }
            return
        }
        phase = .result
        await resolveVersions(candidates)
    }

    private func kugouHits(pcm: Data) async -> [RecognizeCandidate] {
        do {
            return try await KugouRecognizer.recognize(pcm: pcm)
        } catch {
            channelError = "酷狗通道：\(error.localizedDescription)"
            return []
        }
    }

    private func neteaseHits(pcm: Data) async -> [RecognizeCandidate] {

        guard pcm.count >= 8_000 * 2 * 11 else { return [] }
        guard await NeteaseFingerprint.shared.waitReady() else { return [] }
        guard let fingerprint = await NeteaseFingerprint.shared.encode(pcm16: pcm) else {
            channelError = "网易通道：指纹生成失败"
            return []
        }
        do {
            return try await NeteaseRecognizer.recognize(fingerprint: fingerprint)
        } catch {
            channelError = "网易通道：\(error.localizedDescription)"
            return []
        }
    }








    private func resolveVersions(_ candidates: [RecognizeCandidate]) async {
        guard let first = candidates.first else { return }
        isResolvingVersions = true
        defer { isResolvingVersions = false }


        let ordered = await withTaskGroup(of: (Int, Song?).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask { (index, await Self.resolveExact(candidate)) }
            }
            var rows: [(Int, Song?)] = []
            for await row in group { rows.append(row) }
            return rows.sorted { $0.0 < $1.0 }
        }
        let candidateSongs = ordered.compactMap { $0.1 }


        guard let hit = ordered.first(where: { $0.1 != nil }), let main = hit.1 else {
            recognized = first
            resolved = nil
            versions = []
            originalVersionID = nil
            await fillOtherVersions(for: first, candidateSongs: [], resolved: nil)
            return
        }
        recognized = candidates[min(hit.0, candidates.count - 1)]
        resolved = main
        library.recordRecognized(main)




        await fillOtherVersions(for: recognized ?? first,
                                candidateSongs: candidateSongs,
                                resolved: main)
    }


    private static func resolveExact(_ candidate: RecognizeCandidate) async -> Song? {
        let keyword = "\(candidate.title) \(candidate.artist)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return nil }
        // search-pool-ok：识曲主结果——候选来自指纹通道，挑选走 RecognizeResolveRules.pick（全局身份口径）
        let result = await SearchService.shared.searchRanked(keyword: keyword, limit: 20)
        return RecognizeResolveRules.pick(from: result.songs, candidate: candidate)
    }


    private func fillOtherVersions(for candidate: RecognizeCandidate,
                                   candidateSongs: [Song],
                                   resolved: Song?) async {

        let coreTitle = StudioPick.coreName(candidate.title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let titleKeyword = coreTitle.isEmpty ? candidate.title : coreTitle

        var pool = candidateSongs
        if !titleKeyword.isEmpty {
            // search-pool-ok：「其他版本」是候选池，挑选由 StudioPick / OriginalRules 负责
            let broad = await SearchService.shared.searchRanked(keyword: titleKeyword, limit: 30)
            pool.append(contentsOf: StudioPick.dedupeRecordings(
                StudioPick.sameSongVersions(broad.songs, matching: candidate.title)))
        }




        let consensus = OriginalRules.consensusOriginalArtist(in: pool)
        consensusOriginal = consensus
        let heardArtist = resolved?.singer ?? candidate.artist
        pool = pool.filter {
            OriginalRules.belongsToSameSong($0, heardArtist: heardArtist,
                                            consensusOriginal: consensus)
        }


        let others = StudioPick.excludingRecording(of: resolved, from: pool)
        var seen = Set<String>()
        var rows: [Song] = []
        for song in others {
            let recording = StudioPick.recordingKey(song)
            let key = recording.isEmpty ? song.id : recording
            if seen.insert(key).inserted { rows.append(song) }
        }

        originalVersionID = OriginalRules.confirmedOriginalID(in: rows)
        versions = rows
            .sorted { a, b in
                let oa = a.id == originalVersionID
                let ob = b.id == originalVersionID
                if oa != ob { return oa && !ob }
                let sa = NameMatch.singerMatches(candidate.artist, a.singer)
                let sb = NameMatch.singerMatches(candidate.artist, b.singer)
                if sa != sb { return sa && !sb }
                let ca = StudioPick.isCleanTitle(a.name)
                let cb = StudioPick.isCleanTitle(b.name)
                if ca != cb { return ca && !cb }
                return a.duration < b.duration
            }
            .prefix(10)
            .map { $0 }
    }
}



private struct FingerprintHostView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        container.isUserInteractionEnabled = false
        let web = NeteaseFingerprint.shared.hostWebView()
        web.frame = container.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(web)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}


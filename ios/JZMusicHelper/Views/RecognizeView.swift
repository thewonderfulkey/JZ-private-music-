import SwiftUI

// MARK: - 识曲（设计稿 §3.8）
//
// 三条链路叠在一起：
//   麦克风（AudioCapture，8k 单声道 16bit）
//     → 酷狗指纹通道（KugouRecognizer，先 6 秒偷一次跑，没对上再录满）
//     → 统一打分（RecognizeScore：原唱标记 / 裸名 / 专辑 / 时长 / 位次）
//     → 结果卡 + 「其他版本」（走现有跨平台搜索，播放也走它）
//
// 网易通道（afp wasm）留到下一轮：它要 12 秒窗口 + WKWebView 跑 wasm，
// 和这一轮的采集/打分/页面解耦，不影响先上酷狗这一路。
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
    /// 「其他版本」里唯一一条该打「原唱」的 id；nil = 这一组没有可标的原唱
    @State private var originalVersionID: String?
    /// 平台"翻唱指向"投票出来的**唯一**原唱名（2026-12-01 第四轮）。
    /// 曲肖冰《谁》平台只说了"是翻唱"没说原唱是谁，靠同名条目里"这是 X 的翻唱"的票推出来。
    /// 票不唯一就不填 —— 宁可只写「翻唱」，也不把同名的**另一首歌**当原唱（蔡健雅那次）。
    @State private var consensusOriginal: String?
    @State private var isResolvingVersions = false

    @State private var task: Task<Void, Never>?
    @State private var capture = AudioCapture()
    /// 单通道失败的原因（两条都空时用它决定文案，避免把网络问题说成"没听出来"）
    @State private var channelError: String?

    /// 先问一次酷狗的时长（与 Android `EARLY_SECONDS` 一致）
    private let earlySeconds = 6

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.l) {
                // 第三十二轮：舞台从"整页渐变的一颗圈"换成 RecognizeStage（声波/频谱/倒计时/雷达）。
                RecognizeStage(phase: phase,
                               level: level,
                               remaining: remaining,
                               totalSeconds: settings.recognizeSeconds,
                               onTap: handleMicTap)
                phaseText
                resultSlot
                recentSection
                // 迷你条是浮层：末尾让出高度（第五轮反馈 ⑨）
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.m)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        // 网易指纹引擎（WKWebView 跑 wasm）必须挂在视图层级里才保证执行 JS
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
        // 第三十二轮：五个 Tab 改成常驻保活（切走不再触发 onDisappear），
        // 所以"切走就停录"要显式盯 router.tab，否则麦克风会在后台一直录。
        .onChange(of: router.tab) { _, newTab in
            guard newTab != .recognize else { return }
            if phase == .listening || phase == .recognizing {
                cancelListen()
            }
        }
        // 同理：全屏播放页盖上来时也别继续录（常驻 Tab 不会触发 onDisappear）
        .onChange(of: router.showPlayer) { _, showing in
            guard showing else { return }
            if phase == .listening || phase == .recognizing {
                cancelListen()
            }
        }
        // App Intent（「听歌识曲」快捷指令）进来时自动开始听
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

    // MARK: 阶段文案
    //
    // 第三十二轮：文案不再跟着整页一起 0.6s 渐变。每个阶段是一条独立短句，
    // 插入时 6pt 上浮 + 淡入（0.18s），移出只淡出；舞台、按钮、结果卡各走各的动画。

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

    // MARK: 结果
    //
    // 结果卡单独占一个"插槽"：只有它的插入/移出走 resultIn（从下方 12pt 顶上来），
    // 舞台与文案不受这条 spring 影响。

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
                                // 队列 = 「其他版本」这一列（含原唱）。解析不出别名时 QueueScope 会退回单曲。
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
        // 2026-12-01：这句以前被当成"原唱"的证据（恒真式）。现在只用来回答
        // "我们是不是真的找到了听到的那一条录音"，不再参与任何标签判断。
        if resolved != nil, candidateMatchesResolved { parts.append("与候选同歌手同长") }
        return parts.joined(separator: " · ")
    }

    /// 主结果这条录音是不是原唱（同一首歌 + 裸名 + 歌手匹配 + 时长对得上）
    ///
    /// ⚠️ 2026-12-01 起**不再用于判断"原唱"**。它是恒真式：resolved 本来就按
    /// "跟候选同歌手 + 同时长"筛出来，拿它去证明原唱等于用结论证明结论（《谁》/葵葵子
    /// 被标成原唱就是这条）。留着它只是为了「识别依据」那一行的小字。
    private var candidateMatchesResolved: Bool {
        guard let recognized, let resolved else { return false }
        return StudioPick.isOriginalRecording(resolved,
                                              title: recognized.title,
                                              artist: recognized.artist,
                                              durationSec: recognized.durationSec)
    }

    // 卡面显示的必须是**将要播放的那条**（resolved）；候选只用于「识别依据」。
    // 2026-11-29 v2.4.140：旧卡面显示候选、播放/封面用 resolved，两条 Song 会各说各话。
    private var cardTitle: String { resolved?.name ?? recognized?.title ?? "" }
    private var cardArtist: String { resolved?.singer ?? recognized?.artist ?? "" }
    private var cardAlbum: String { resolved?.album ?? recognized?.album ?? "" }

    /// 结果卡标签（2026-12-01 重写，老板《谁》事故）。
    ///
    /// 旧实现用 `mainIsOriginal`（歌手 == 候选歌手）推原唱 —— 恒真式，翻唱必中。
    /// 现在只认外部证据：平台对**将要播放的那条**的标注 > 通道自己的翻唱标记 > 歌名/专辑像变体。
    /// 都没有 → 不标（宁可少说，不要说错）。
    ///
    /// 「其他版本」里已经有确认原唱、而平台只说了"是翻唱"没说原唱是谁时，用那一行的歌手补上，
    /// 这样卡面能直接回答老板的问题："翻唱 · 原唱：廖俊涛"。
    private var mainBadge: String? {
        guard let recognized else { return nil }
        // 2026-12-01 第四轮：原唱名只认平台"翻唱指向"的**唯一共识**。
        // 上一轮是"从「其他版本」里挑一条标了原唱的行，把它的歌手当原唱"——
        // 《谁》底下还有蔡健雅 2009 那首**不同的歌**，于是曲肖冰这版被标成"原唱：蔡健雅"。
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

    /// 版本行：标签只给**平台票选出的那一条**（`originalVersionID`），文案跟着录音形态走
    /// （录音室「原唱」/ 现场「原唱(Live)」）。
    /// 第三十三轮：旧规则只看这一行自己的歌名/歌手，没校验「是不是同一首歌」，
    /// 结果同歌手的其他歌全被打成原唱（真机截图六条全中）。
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

    /// 所有"点一行就播"的地方走这一个口（其他版本 / 最近识过 / 主结果播放键）。
    /// 第三十三轮：点歌不再给触觉——老板要的是 Light Player 那种高亮，不是震动。
    ///
    /// 2026-12-10（老板第三次报"听歌识曲的播放列表依旧只有一首"）：
    /// 这里原来调 `player.playSingle(song)`，而 `playSingle` 就是 `play(queue: [song])` ——
    /// 从设计上就不存在"列表"，所以不管前面摆了多少行，播放列表永远只有点中的那一首。
    /// 现在走全局唯一口径 `QueueScope`（Services/PlaybackRules.swift）：
    /// 点中的那首在 `list` 里 → **整列当队列**；不在 → 退回单曲（与旧行为一致）。
    /// 以后新页面也不许自己决定"要不要整列"，一律调它。
    private func play(_ song: Song, in list: [Song]) {
        // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
        // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
        library.recordPlayed(song)
        let scope = QueueScope.pair(list, tapped: song)
        RowTap.afterHighlight {
            player.play(queue: scope.songs, startAt: scope.index)
            router.showPlayer = true
        }
    }

    // MARK: 最近识过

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
                        // r79（老板："识曲的历史现在无法点击播放"）：以前这里只是一行 `SongRow`，
                        // 没有任何手势——点上去什么都不发生。现在整行可点，行为与「其他版本」
                        // 那一段完全一致：起播这首 + 记一次播放 + 打开播放页。
                        Button {
                            RowTapFlash.shared.flash(song.id)
                            // 队列 = 屏幕上这一列「最近识过」（最多 10 条），与"点行=这一列"同一个口径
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

    // MARK: 状态机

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
        // 只在**真的在录**的时候收尾。
        // 以前这里无条件 `capture.cancel()` → `AudioCapture.stop()` → `restorePlaybackSession()`
        // 会 setActive(false) 一次再重开，等于把正在放歌的音频会话掐断（表现为"切个 Tab 歌就停了"）。
        if capture.isRunning { capture.cancel() }
        phase = .idle
        remaining = settings.recognizeSeconds
        level = 0
    }

    private func listen() async {
        // 权限：被拒时给一句能执行的话，不弹系统说明
        let granted = await capture.requestPermission()
        guard granted else {
            phase = .failed("没有麦克风权限。到「设置 → JZ 音乐 → 麦克风」里打开再试。")
            return
        }
        if Task.isCancelled { return }

        // 识曲前一定先暂停自己的播放（否则麦克风收的是自己放的歌）。
        // 第四十轮：这条不再是设置项——不暂停就根本识别不了，没得选。
        if player.isPlaying {
            player.toggle()
        }

        capture.onLevel = { value in
            // RMS 原始值很小（外放音乐大约 0.02…0.2），直接画频谱几乎不动。
            // 先放大 5.5 倍再夹到 0…1，并做一次低通（新值 45%），条子才不会一格一格跳。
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

            // 6 秒先问一次：命中就提前收工，常见情况 6~7 秒出结果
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

    /// 提前收工：只要酷狗这条通道有命中就先用它（网易要 12 秒窗口，这时候还没采够）
    private func earlyHit(pcm: Data) async -> Bool {
        guard pcm.count >= 8_000 * 2 else { return false }
        guard let hits = try? await KugouRecognizer.recognize(pcm: pcm),
              !hits.isEmpty else { return false }
        phase = .result
        // 触觉统一由 RecognizeStage 在 phase 变化时给（这里再给一次会成功两下）
        await resolveVersions(hits)
        return true
    }

    /// 两条通道按"酷狗优先"取顺序，**不再打分、不再聚类、不再互证**
    ///
    /// 老板 2026-12-01：「第一名的直接返回，剩下的放到其他版本」。
    /// 指纹服务方有真实用户行为数据，排序比我们准；我们那套打分真机上把正确答案打到倒数第一。
    /// 网易只在酷狗一条都没回的时候才用（它的 afp 指纹要 12 秒窗口，平时也来不及）。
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
        // 网易指纹要 12 秒窗口，喂 8 秒会直接 noMatchReason=10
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

    /// 按官方顺序把候选落到**可播的** Song 上
    ///
    /// 结构（就三步，没有打分）：
    ///   ① 每个候选各搜一次（并发），用「歌名 + 歌手 + 时长 ≤5s」那道闸挑出同一条录音；
    ///   ② 按官方顺序，**第一条解析成功的当主结果**（解不出来就顺延下一位——
    ///      这是"能不能播"的兜底，不是重新排序）；
    ///   ③ 其余候选 + 同名搜索补进来的版本，一起进「其他版本」（去重）。
    private func resolveVersions(_ candidates: [RecognizeCandidate]) async {
        guard let first = candidates.first else { return }
        isResolvingVersions = true
        defer { isResolvingVersions = false }

        // ① 并发解析（候选最多 5 条，串行会一条一条等网络）
        let ordered = await withTaskGroup(of: (Int, Song?).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask { (index, await Self.resolveExact(candidate)) }
            }
            var rows: [(Int, Song?)] = []
            for await row in group { rows.append(row) }
            return rows.sorted { $0.0 < $1.0 }
        }
        let candidateSongs = ordered.compactMap { $0.1 }

        // ② 官方顺序里的第一条可播项 = 主结果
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

        // ③ 其他版本 = 其余候选 + 同名搜索（原唱 / 别的平台）。
        // 搜索用**主结果那条**的歌名（不是官方第 1 名），否则主结果顺延之后
        // 「其他版本」会围着一条没播的候选转。
        await fillOtherVersions(for: recognized ?? first,
                                candidateSongs: candidateSongs,
                                resolved: main)
    }

    /// 一个候选 → 一条可播 Song（搜「歌名 + 歌手」，再用身份+时长闸挑同一条录音）
    private static func resolveExact(_ candidate: RecognizeCandidate) async -> Song? {
        let keyword = "\(candidate.title) \(candidate.artist)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return nil }
        // search-pool-ok：识曲主结果——候选来自指纹通道，挑选走 RecognizeResolveRules.pick（全局身份口径）
        let result = await SearchService.shared.searchRanked(keyword: keyword, limit: 20)
        return RecognizeResolveRules.pick(from: result.songs, candidate: candidate)
    }

    /// 「其他版本」：候选优先，再用同名搜索补齐（保留 v2.4.140 的"按歌名单独搜"口径）
    private func fillOtherVersions(for candidate: RecognizeCandidate,
                                   candidateSongs: [Song],
                                   resolved: Song?) async {
        // 只搜"核心歌名"：去掉 (活凤版)/(Live) 这类后缀，才能把别的版本/原唱捞回来。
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

        // 2026-12-01 第四轮：同名底下可能有好几首**不同的歌**（《谁》就有廖俊涛 2017 和
        // 蔡健雅 2009《若你碰到他》两首）。先让平台自己投票选出唯一原唱，再按
        // 「同歌手 或 原唱本人」把池子收窄——蔡健雅那首会被挡在「其他版本」外面。
        let consensus = OriginalRules.consensusOriginalArtist(in: pool)
        consensusOriginal = consensus
        let heardArtist = resolved?.singer ?? candidate.artist
        pool = pool.filter {
            OriginalRules.belongsToSameSong($0, heardArtist: heardArtist,
                                            consensusOriginal: consensus)
        }

        // 剔掉主结果那条（含它在别的平台的副本），按录音去重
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

// MARK: - 指纹引擎宿主（1×1）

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


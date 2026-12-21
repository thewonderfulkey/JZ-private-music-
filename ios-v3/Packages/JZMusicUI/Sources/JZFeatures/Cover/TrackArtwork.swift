import SwiftUI
import JZCore
import JZUI

// MARK: - 封面解析环境注入（App 根层注入一次；T1/T4 直接使用 TrackArtwork）

private struct CoverResolverKey: EnvironmentKey {
    static let defaultValue: (any CoverResolving)? = nil
}

public extension EnvironmentValues {
    /// 封面解析端口：由 App 根层注入一次，`TrackArtwork` 只读它；未注入时只直读已有 URL，不搜索、不崩。
    var coverResolver: (any CoverResolving)? {
        get { self[CoverResolverKey.self] }
        set { self[CoverResolverKey.self] = newValue }
    }
}

public extension View {
    /// 注入封面解析器（App 根层，与 `.remoteImageLoader(...)` 并列）。
    func coverResolver(_ resolver: (any CoverResolving)?) -> some View {
        environment(\.coverResolver, resolver)
    }
}

// MARK: - TrackArtwork（歌曲封面唯一视图；T1/T4 接入点）

/// 歌曲封面统一视图（M8-6 T7）：固定槽位 + 直读已有 URL/本地旁车 + 失败/为空时走 `CoverResolving` + 兜底占位。
///
/// 行为：
/// 1. 候选直读顺序：`fallbackURL`（调用方已有地址）→ `track.coverURL`；远程 http(s) 与本地旁车
///    （`Download/Cover/...`、`file://`、绝对路径）都可直读，0 搜索请求；
/// 2. 两者都为空（或非本地/远程可识别来源）时，若环境注入了 `coverResolver` 且非 B 站榜行，
///    调 `cover(for:)` 取兜底；B 站榜行只认行内封面（FR-HOME-009），不走兜底；
/// 3. 直读图片加载/解码失败 → 回报 `reportImageFailure`（判死 + 负缓存）→ 再走 resolver 兜底；
///    兜底图也失败 → 保持占位，不再循环；
/// 4. 占位统一 `Palette.surface` 底 + `music.note`（符号对读屏隐藏），槽位尺寸恒定，不因无图收缩/跳动；
/// 5. 不修改 `track`、不写记录；图片字节加载仍只走 `RemoteImage`/`RemoteImageLoading`；
/// 6. 不设 accessibility label（行朗读/播放页按钮语义由调用方负责）；`identifier` 透传给容器，便于 UI 用例定位。
@MainActor
public struct TrackArtwork: View {
    private let track: DisplayedTrack
    private let side: CGFloat
    private let cornerRadius: CGFloat
    private let fallbackURL: String?
    private let identifier: String?

    @Environment(\.coverResolver) private var resolver
    @State private var source: CoverResolution?
    @State private var sourceIsDirect = false
    @State private var startedKey: String?
    @State private var failedURLs: [String] = []

    public init(track: DisplayedTrack,
                side: CGFloat,
                cornerRadius: CGFloat,
                fallbackURL: String? = nil,
                identifier: String? = nil) {
        self.track = track
        self.side = side
        self.cornerRadius = cornerRadius
        self.fallbackURL = fallbackURL
        self.identifier = identifier
    }

    public var body: some View {
        identified(content)
    }

    // MARK: - 布局（固定槽位）

    @ViewBuilder
    private var content: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Palette.surface)
            resolvedContent
        }
        .frame(width: max(side, 1), height: max(side, 1))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .contentShape(Rectangle())
        .task(id: taskKey) { await begin() }
    }

    @ViewBuilder
    private var resolvedContent: some View {
        switch source {
        case .some(.remote(let urlString)):
            RemoteImage(urlString: urlString,
                        contentMode: .fill,
                        maxPixel: maxPixel,
                        onFailure: { handleFailure(urlString, key: taskKey, isDirect: sourceIsDirect) })
        case .some(.local(let path)):
            RemoteImage(urlString: path,
                        contentMode: .fill,
                        maxPixel: maxPixel,
                        onFailure: { handleFailure(path, key: taskKey, isDirect: sourceIsDirect) })
        case .some(.none), .none:
            placeholder
        }
    }

    /// 统一占位：纸面底 + 音符；符号对读屏隐藏（行/播放页自己给语义）。
    private var placeholder: some View {
        ZStack {
            Palette.surface
            Image(systemName: "music.note")
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func identified<Content: View>(_ content: Content) -> some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }

    // MARK: - 直读候选 / 查询 / 解码尺寸

    /// 直读来源：`fallbackURL` 优先、其次 `track.coverURL`；远程 http(s) 与本地旁车都可；非法/拒收形状跳过。
    private var directSource: CoverResolution? {
        for raw in [fallbackURL, track.coverURL] {
            guard let raw, let accepted = CoverPolicy.acceptedExistingSource(raw) else { continue }
            switch accepted {
            case .remote(let url): return .remote(url)
            case .local(let path): return .local(path)
            }
        }
        return nil
    }

    private var directRawString: String? {
        directSource?.imageURLString ?? fallbackURL ?? track.coverURL
    }

    private var query: CoverQuery {
        CoverQuery(track: track,
                   existingURL: directRawString,
                   localCoverHint: fallbackURL.flatMap { ImagePolicy.localFilePath($0) })
    }

    /// 任务键：曲目身份/直读 URL/fallback 变化时重跑（纯内存，不参与缓存键）。
    private var taskKey: String {
        let artists = track.artists.joined(separator: "/")
        let duration = Int(track.duration.rounded())
        return "\(track.id.key)|\(track.title)|\(artists)|\(track.album)|\(duration)|\(fallbackURL ?? "-")|\(track.coverURL ?? "-")"
    }

    /// 按展示边长给解码上限（唯一策略在 `ImagePolicy.downsampleMaxPixel`；行/模块 160，大卡 312，播放页约 870）。
    private var maxPixel: Int {
        ImagePolicy.downsampleMaxPixel(forSide: Double(side))
    }

    // MARK: - 加载流程

    private func begin() async {
        let key = taskKey
        guard startedKey != key else { return }
        startedKey = key
        source = nil
        sourceIsDirect = false
        failedURLs = []

        if let direct = directSource {
            // 已判死的直读 URL 不再重复拉图（防每次出现都打 404）；直接走兜底解析。
            if let resolver, let raw = direct.imageURLString,
               await resolver.isKnownDeadURL(raw) {
                if CoverPolicy.allowsFallback(track), CoverPolicy.hasResolvableIdentity(track) {
                    await resolve(using: resolver, key: key)
                } else {
                    source = .none
                }
                return
            }
            source = direct
            sourceIsDirect = true
            return
        }
        guard CoverPolicy.allowsFallback(track),
              CoverPolicy.hasResolvableIdentity(track),
              let resolver else {
            source = .none
            return
        }
        await resolve(using: resolver, key: key)
    }

    private func resolve(using resolver: any CoverResolving, key: String) async {
        let request = query
        let result = await resolver.cover(for: request)
        guard !Task.isCancelled, startedKey == key else { return }
        if let value = result.imageURLString, failedURLs.contains(value) {
            source = .none
            return
        }
        source = result
        sourceIsDirect = false
    }

    /// 图片加载/解码失败：记死链 → （直读失败）再走 resolver 兜底；兜底失败或 B 站行 → 占位，不循环。
    private func handleFailure(_ urlString: String, key: String, isDirect: Bool) {
        guard startedKey == key, !failedURLs.contains(urlString) else { return }
        failedURLs.append(urlString)
        let request = query
        let resolver = self.resolver
        let canFallback = isDirect
            && CoverPolicy.allowsFallback(track)
            && CoverPolicy.hasResolvableIdentity(track)
        Task { @MainActor in
            if let resolver {
                await resolver.reportImageFailure(urlString: urlString, for: request)
            }
            guard startedKey == key else { return }
            if canFallback, let resolver {
                await resolve(using: resolver, key: key)
            } else {
                source = .none
            }
        }
    }
}

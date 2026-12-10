import SwiftUI

// MARK: - 发现页 BANNER 轮播（2026-11-27，发现页 2.0 Task 5）
//
// 老板口径：能滑、**不能关**、只跳站内。
//   · 2026-11-27 晚：老板明确「我不希望能关，这当作一个新的模块」——所以右上角没有 X，
//     BANNER 和"最新单曲」「歌单广场」一样是常驻模块；
//   · 图与落点全部来自网易首页 banner（`NeteaseDiscover.banners`），
//     外链（演出/广告）在 `BannerRules.usable` 里就被过滤掉，点不出去；
//   · 落点是**通用歌单页**（`NeteasePlaylistView`）——实测那 4 条站内 banner 全是歌单
//     （targetType 1000），没有一条是单曲，所以歌单页是唯一能真听歌的落点。
//
// 组件自己不管取数：`DiscoverFeed.banners` 已经是过滤过、按天缓存过的那一份。

struct DiscoverBannerCarousel: View {

    /// 已经过滤好的 banner（站内可跳）
    let banners: [NeteaseBannerItem]

    @State private var index: Int = 0

    /// 高度跟随 Dynamic Type，但给一个舒服的宽高比区间（16:9 偏矮，3:2 偏方）
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 148

    var body: some View {
        if BannerRules.shouldShow(count: banners.count) {
            carousel
                .overlay(alignment: .bottom) {
                    if BannerRules.shouldAutoAdvance(count: banners.count) {
                        pageDots
                    }
                }
                .accessibilityElement(children: .contain)
        }
    }

    private var carousel: some View {
        TabView(selection: $index) {
            ForEach(Array(banners.enumerated()), id: \.offset) { offset, banner in
                NavigationLink {
                    NeteasePlaylistView(playlistID: banner.playlistID ?? "",
                                        fallbackTitle: banner.title)
                } label: {
                    cell(banner)
                }
                .buttonStyle(.pressSubtle)
                .tag(offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: height)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        .onChange(of: index) { _, new in
            // 用户手动滑到别的位置后，自动轮播从新位置继续（不"抢回去"）
            _ = BannerRules.nextIndex(current: new, count: banners.count)
        }
        .task(id: banners.count) {
            // 只有 1 条不启定时器；也不在拖动中推进
            guard BannerRules.shouldAutoAdvance(count: banners.count) else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(BannerRules.autoAdvanceSec * 1_000_000_000))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    index = BannerRules.advanced(from: index, count: banners.count)
                }
            }
        }
        // 把整组 banner 图先拉进缓存（同一套 `CoverImageCache`，inFlight 会去重）：
        // 轮播转一圈回来、以及下次启动，都是直接命中，不会再出现"翻到新图先黑一下"。
        .task(id: banners.map(\.image).joined(separator: "|")) {
            for banner in banners {
                guard !Task.isCancelled else { return }
                guard let url = URL(string: banner.image) else { continue }
                _ = await CoverImageCache.shared.image(for: url, maxPixel: BannerRules.maxPixel)
            }
        }
    }

    private func cell(_ banner: NeteaseBannerItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            // 2026-12-10（老板："BANNER 时长会出现黑屏，是不是图片没缓存"）：
            // 是。以前用 `AsyncImage`，每翻一页都可能重新拉一次；而占位是 `paperElevated`，
            // 在深色主题下就是一块黑 —— 看起来就是"黑屏闪一下"。
            // 现在走全 App 同一套 `CoverImageCache`（内存 + 磁盘），并预取相邻几张。
            BannerImage(url: banner.image)

            // 底部压一层暗角：图可能很亮，白字压不住（只在真有文案时才需要）
            if let caption = BannerRules.caption(banner.title) {
                LinearGradient(colors: [.black.opacity(0.0), .black.opacity(0.55)],
                               startPoint: .center, endPoint: .bottom)
                Text(caption)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .padding(.horizontal, Tokens.Spacing.s)
                    .padding(.bottom, Tokens.Spacing.s)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel(BannerRules.caption(banner.title) ?? "推荐歌单")
        .accessibilityHint("点一下打开这个歌单")
    }

    private var pageDots: some View {
        HStack(spacing: 5) {
            ForEach(banners.indices, id: \.self) { i in
                Capsule()
                    .fill(i == index ? Color.white : Color.white.opacity(0.45))
                    .frame(width: i == index ? 14 : 5, height: 5)
            }
        }
        .padding(.bottom, 8)
        .animation(Tokens.Motion.stateChange, value: index)
        .accessibilityHidden(true)
    }
}

/// Banner 图：走全 App 同一套 `CoverImageCache`（内存 + 磁盘），加载完淡入。
/// 以前用 `AsyncImage`：它是独立的 URLSession 缓存，翻页时经常重新拉，
/// 深色主题下那块占位底色就是"黑屏"。
private struct BannerImage: View {

    let url: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Tokens.Palette.paperElevated
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: url) {
            guard !url.isEmpty, let parsed = URL(string: url) else { return }
            let loaded = await CoverImageCache.shared.image(for: parsed, maxPixel: BannerRules.maxPixel)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) { image = loaded }
        }
    }
}

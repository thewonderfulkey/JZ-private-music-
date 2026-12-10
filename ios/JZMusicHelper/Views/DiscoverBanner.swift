import SwiftUI













struct DiscoverBannerCarousel: View {


    let banners: [NeteaseBannerItem]

    @State private var index: Int = 0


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

            _ = BannerRules.nextIndex(current: new, count: banners.count)
        }
        .task(id: banners.count) {

            guard BannerRules.shouldAutoAdvance(count: banners.count) else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(BannerRules.autoAdvanceSec * 1_000_000_000))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    index = BannerRules.advanced(from: index, count: banners.count)
                }
            }
        }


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




            BannerImage(url: banner.image)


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

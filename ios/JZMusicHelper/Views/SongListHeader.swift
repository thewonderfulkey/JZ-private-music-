import SwiftUI

































struct ListSearchField: View {

    @Binding var state: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"

    var body: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $state.typed)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                .submitLabel(.search)
                .onSubmit { KeyboardDismiss.dismiss() }
                .accessibilityLabel(placeholder)
            Button {
                state.clear()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("清除搜索")
            // 常驻同一位置：首个字符时只变透明度，不插入/移除视图。
            // 条件插入会让 HStack 重新布局、TextField 被重建，第一次输入就丢焦点（2026-12-12 报障）。
            .opacity(state.typed.isEmpty ? 0 : 1)
            .disabled(state.typed.isEmpty)
            .accessibilityHidden(state.typed.isEmpty)
        }

        .animation(.easeOut(duration: 0.16), value: state.typed.isEmpty)
        .padding(.leading, Tokens.Spacing.s)
        .padding(.trailing, Tokens.Spacing.xxs)
        .frame(minHeight: 38)
        .background(Capsule().fill(Tokens.Palette.paperElevated))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}











struct SongActionRow<Leading: View>: View {

    var isEnabled: Bool = true
    var compact: Bool = false
    var onPlayAll: () -> Void
    var onShuffle: () -> Void

    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s) {
            leading()
            PlayAllButtons(isEnabled: isEnabled, compact: compact) {
                onPlayAll()
            } onShuffle: {
                onShuffle()
            }
            Spacer(minLength: Tokens.Spacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SongActionRow where Leading == EmptyView {


    init(isEnabled: Bool = true,
         compact: Bool = false,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void) {
        self.init(isEnabled: isEnabled,
                  compact: compact,
                  onPlayAll: onPlayAll,
                  onShuffle: onShuffle,
                  leading: { EmptyView() })
    }
}





struct SongHeaderCaption: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}




struct SongHeaderSearch: View {

    @Binding var search: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"

    var shownCount: Int? = nil

    var totalCount: Int? = nil

    /// 计数行只改文字，不改「有没有这一行」。
    /// 2026-12-12 真机复现：`if let …, let text = …` 让这一行在第一个字符时被插入，
    /// List 段头随之重建，TextField 立刻丢第一响应者（键盘收起、后面的字打不进去）。
    /// 对照：歌手页同样在段头里放搜索框、但没有这行，首字符焦点保持。
    private var metaText: String? {
        guard let shownCount, let totalCount else { return nil }
        return SongListFilter.filteredMetaText(shown: shownCount,
                                               total: totalCount,
                                               query: search.committed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            ListSearchField(state: $search, placeholder: placeholder)


            Text(metaText ?? " ")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .opacity(metaText == nil ? 0 : 1)
                .accessibilityHidden(metaText == nil)
        }
    }
}





struct SongHeaderStack<Content: View>: View {

    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            content()
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.xs)

        .background(Tokens.Palette.paper)
    }
}


















private enum BrandMark {



    static let kuwoRingCX: CGFloat = 50.17
    static let kuwoRingCY: CGFloat = 52.82

    static let kuwoRingRX: CGFloat = 43.49
    static let kuwoRingRY: CGFloat = 44.41
    static let kuwoRingThickness: CGFloat = 5.61


    static let netease: [[CGPoint]] = [
            [CGPoint(x: 63.31, y: 9.61), CGPoint(x: 58.56, y: 11.13), CGPoint(x: 54.2, y: 15.03), CGPoint(x: 52.31, y: 19.78), CGPoint(x: 52.37, y: 24.53), CGPoint(x: 52.44, y: 28.73), CGPoint(x: 47.96, y: 30.52), CGPoint(x: 43.2, y: 33.33), CGPoint(x: 38.82, y: 37.68), CGPoint(x: 36.01, y: 42.43), CGPoint(x: 34.61, y: 47.18), CGPoint(x: 34.38, y: 51.93), CGPoint(x: 35.34, y: 56.69), CGPoint(x: 37.8, y: 61.44), CGPoint(x: 42.1, y: 65.65), CGPoint(x: 46.85, y: 67.92), CGPoint(x: 51.6, y: 68.51), CGPoint(x: 56.35, y: 67.71), CGPoint(x: 61.1, y: 65.21), CGPoint(x: 65.07, y: 60.77), CGPoint(x: 66.99, y: 56.02), CGPoint(x: 67.47, y: 51.27), CGPoint(x: 66.79, y: 46.52), CGPoint(x: 65.52, y: 41.77), CGPoint(x: 65.11, y: 37.72), CGPoint(x: 69.5, y: 39.37), CGPoint(x: 74.0, y: 43.54), CGPoint(x: 76.82, y: 48.29), CGPoint(x: 78.25, y: 53.04), CGPoint(x: 78.62, y: 57.79), CGPoint(x: 77.97, y: 62.54), CGPoint(x: 76.22, y: 67.29), CGPoint(x: 73.03, y: 72.04), CGPoint(x: 68.51, y: 76.24), CGPoint(x: 63.76, y: 79.1), CGPoint(x: 59.01, y: 80.87), CGPoint(x: 54.25, y: 81.81), CGPoint(x: 49.5, y: 81.95), CGPoint(x: 44.75, y: 81.31), CGPoint(x: 40.0, y: 79.85), CGPoint(x: 35.25, y: 77.42), CGPoint(x: 30.51, y: 73.75), CGPoint(x: 26.46, y: 69.06), CGPoint(x: 23.76, y: 64.31), CGPoint(x: 22.07, y: 59.56), CGPoint(x: 21.23, y: 54.81), CGPoint(x: 21.16, y: 50.06), CGPoint(x: 21.86, y: 45.3), CGPoint(x: 23.43, y: 40.55), CGPoint(x: 25.99, y: 35.8), CGPoint(x: 29.86, y: 31.08), CGPoint(x: 34.59, y: 27.23), CGPoint(x: 39.33, y: 24.63), CGPoint(x: 42.16, y: 20.66), CGPoint(x: 39.33, y: 16.85), CGPoint(x: 34.59, y: 17.72), CGPoint(x: 29.83, y: 20.4), CGPoint(x: 25.1, y: 24.1), CGPoint(x: 20.83, y: 28.73), CGPoint(x: 17.65, y: 33.48), CGPoint(x: 15.4, y: 38.23), CGPoint(x: 13.89, y: 42.98), CGPoint(x: 13.03, y: 47.73), CGPoint(x: 12.82, y: 52.49), CGPoint(x: 13.15, y: 57.24), CGPoint(x: 14.11, y: 61.99), CGPoint(x: 15.74, y: 66.74), CGPoint(x: 18.13, y: 71.49), CGPoint(x: 21.47, y: 76.24), CGPoint(x: 25.86, y: 80.78), CGPoint(x: 30.61, y: 84.35), CGPoint(x: 35.36, y: 86.9), CGPoint(x: 40.11, y: 88.68), CGPoint(x: 44.86, y: 89.78), CGPoint(x: 49.61, y: 90.26), CGPoint(x: 54.36, y: 90.14), CGPoint(x: 59.12, y: 89.4), CGPoint(x: 63.87, y: 88.03), CGPoint(x: 68.62, y: 85.92), CGPoint(x: 73.37, y: 82.99), CGPoint(x: 78.07, y: 78.89), CGPoint(x: 81.85, y: 74.14), CGPoint(x: 84.42, y: 69.39), CGPoint(x: 86.04, y: 64.64), CGPoint(x: 86.85, y: 59.89), CGPoint(x: 86.92, y: 55.14), CGPoint(x: 86.26, y: 50.39), CGPoint(x: 84.77, y: 45.64), CGPoint(x: 82.35, y: 40.88), CGPoint(x: 78.63, y: 36.15), CGPoint(x: 73.92, y: 32.31), CGPoint(x: 69.17, y: 29.93), CGPoint(x: 64.42, y: 28.62), CGPoint(x: 61.22, y: 25.97), CGPoint(x: 60.57, y: 21.22), CGPoint(x: 64.09, y: 17.83), CGPoint(x: 68.84, y: 19.8), CGPoint(x: 73.56, y: 20.24), CGPoint(x: 75.43, y: 15.91), CGPoint(x: 71.93, y: 11.7), CGPoint(x: 67.18, y: 9.75)],
            [CGPoint(x: 54.59, y: 37.24), CGPoint(x: 55.01, y: 37.35), CGPoint(x: 55.37, y: 37.59), CGPoint(x: 55.65, y: 37.95), CGPoint(x: 55.88, y: 38.4), CGPoint(x: 56.07, y: 38.9), CGPoint(x: 56.23, y: 39.45), CGPoint(x: 56.39, y: 40.0), CGPoint(x: 56.55, y: 40.55), CGPoint(x: 56.7, y: 41.1), CGPoint(x: 56.86, y: 41.66), CGPoint(x: 57.02, y: 42.21), CGPoint(x: 57.17, y: 42.76), CGPoint(x: 57.33, y: 43.31), CGPoint(x: 57.49, y: 43.87), CGPoint(x: 57.65, y: 44.42), CGPoint(x: 57.8, y: 44.97), CGPoint(x: 57.96, y: 45.52), CGPoint(x: 58.11, y: 46.08), CGPoint(x: 58.26, y: 46.63), CGPoint(x: 58.4, y: 47.18), CGPoint(x: 58.55, y: 47.73), CGPoint(x: 58.68, y: 48.29), CGPoint(x: 58.8, y: 48.84), CGPoint(x: 58.92, y: 49.39), CGPoint(x: 59.01, y: 49.94), CGPoint(x: 59.08, y: 50.5), CGPoint(x: 59.13, y: 51.05), CGPoint(x: 59.16, y: 51.6), CGPoint(x: 59.15, y: 52.15), CGPoint(x: 59.11, y: 52.71), CGPoint(x: 59.05, y: 53.26), CGPoint(x: 58.95, y: 53.81), CGPoint(x: 58.81, y: 54.36), CGPoint(x: 58.63, y: 54.92), CGPoint(x: 58.41, y: 55.47), CGPoint(x: 58.14, y: 56.02), CGPoint(x: 57.82, y: 56.57), CGPoint(x: 57.43, y: 57.11), CGPoint(x: 57.0, y: 57.63), CGPoint(x: 56.52, y: 58.11), CGPoint(x: 56.0, y: 58.55), CGPoint(x: 55.46, y: 58.94), CGPoint(x: 54.92, y: 59.27), CGPoint(x: 54.36, y: 59.54), CGPoint(x: 53.81, y: 59.75), CGPoint(x: 53.26, y: 59.92), CGPoint(x: 52.71, y: 60.04), CGPoint(x: 52.15, y: 60.13), CGPoint(x: 51.6, y: 60.17), CGPoint(x: 51.05, y: 60.17), CGPoint(x: 50.5, y: 60.14), CGPoint(x: 49.94, y: 60.06), CGPoint(x: 49.39, y: 59.95), CGPoint(x: 48.84, y: 59.79), CGPoint(x: 48.29, y: 59.58), CGPoint(x: 47.73, y: 59.31), CGPoint(x: 47.18, y: 58.99), CGPoint(x: 46.64, y: 58.61), CGPoint(x: 46.11, y: 58.19), CGPoint(x: 45.59, y: 57.71), CGPoint(x: 45.11, y: 57.21), CGPoint(x: 44.68, y: 56.68), CGPoint(x: 44.29, y: 56.13), CGPoint(x: 43.95, y: 55.58), CGPoint(x: 43.66, y: 55.03), CGPoint(x: 43.41, y: 54.48), CGPoint(x: 43.2, y: 53.92), CGPoint(x: 43.03, y: 53.37), CGPoint(x: 42.9, y: 52.82), CGPoint(x: 42.79, y: 52.27), CGPoint(x: 42.72, y: 51.71), CGPoint(x: 42.67, y: 51.16), CGPoint(x: 42.65, y: 50.61), CGPoint(x: 42.66, y: 50.06), CGPoint(x: 42.69, y: 49.5), CGPoint(x: 42.75, y: 48.95), CGPoint(x: 42.84, y: 48.4), CGPoint(x: 42.95, y: 47.85), CGPoint(x: 43.09, y: 47.29), CGPoint(x: 43.26, y: 46.74), CGPoint(x: 43.46, y: 46.19), CGPoint(x: 43.69, y: 45.64), CGPoint(x: 43.95, y: 45.08), CGPoint(x: 44.25, y: 44.53), CGPoint(x: 44.58, y: 43.98), CGPoint(x: 44.94, y: 43.43), CGPoint(x: 45.34, y: 42.87), CGPoint(x: 45.79, y: 42.33), CGPoint(x: 46.26, y: 41.79), CGPoint(x: 46.77, y: 41.26), CGPoint(x: 47.3, y: 40.76), CGPoint(x: 47.85, y: 40.29), CGPoint(x: 48.4, y: 39.86), CGPoint(x: 48.95, y: 39.46), CGPoint(x: 49.5, y: 39.1), CGPoint(x: 50.06, y: 38.77), CGPoint(x: 50.61, y: 38.48), CGPoint(x: 51.16, y: 38.21), CGPoint(x: 51.71, y: 37.96), CGPoint(x: 52.27, y: 37.74), CGPoint(x: 52.82, y: 37.54), CGPoint(x: 53.37, y: 37.38), CGPoint(x: 53.9, y: 37.26), CGPoint(x: 54.4, y: 37.22)],
    ]


    static let kuwoK: [[CGPoint]] = [
            [CGPoint(x: 63.9, y: 30.61), CGPoint(x: 61.1, y: 31.54), CGPoint(x: 59.0, y: 32.94), CGPoint(x: 43.57, y: 48.36), CGPoint(x: 42.41, y: 50.7), CGPoint(x: 42.17, y: 53.97), CGPoint(x: 43.34, y: 56.78), CGPoint(x: 59.0, y: 72.43), CGPoint(x: 60.63, y: 73.6), CGPoint(x: 63.43, y: 74.77), CGPoint(x: 67.17, y: 75.0), CGPoint(x: 69.98, y: 74.3), CGPoint(x: 72.08, y: 73.13), CGPoint(x: 74.88, y: 70.09), CGPoint(x: 76.05, y: 67.52), CGPoint(x: 76.29, y: 63.32), CGPoint(x: 75.58, y: 60.75), CGPoint(x: 72.78, y: 56.78), CGPoint(x: 68.81, y: 53.04), CGPoint(x: 68.81, y: 52.34), CGPoint(x: 73.71, y: 47.43), CGPoint(x: 75.12, y: 45.33), CGPoint(x: 76.05, y: 42.52), CGPoint(x: 76.05, y: 39.25), CGPoint(x: 75.12, y: 36.21), CGPoint(x: 72.31, y: 32.71), CGPoint(x: 68.57, y: 30.84)],
            [CGPoint(x: 35.63, y: 29.21), CGPoint(x: 32.36, y: 30.61), CGPoint(x: 29.56, y: 33.18), CGPoint(x: 28.15, y: 35.75), CGPoint(x: 27.69, y: 37.62), CGPoint(x: 27.69, y: 67.99), CGPoint(x: 29.09, y: 71.73), CGPoint(x: 31.43, y: 74.3), CGPoint(x: 35.16, y: 76.17), CGPoint(x: 39.14, y: 76.4), CGPoint(x: 41.71, y: 75.7), CGPoint(x: 44.04, y: 74.3), CGPoint(x: 46.61, y: 71.26), CGPoint(x: 47.55, y: 68.93), CGPoint(x: 47.78, y: 66.82), CGPoint(x: 40.3, y: 59.35), CGPoint(x: 39.14, y: 57.48), CGPoint(x: 38.2, y: 54.21), CGPoint(x: 38.2, y: 51.17), CGPoint(x: 38.67, y: 49.3), CGPoint(x: 40.07, y: 46.5), CGPoint(x: 47.78, y: 38.55), CGPoint(x: 47.78, y: 37.62), CGPoint(x: 46.14, y: 33.41), CGPoint(x: 43.57, y: 30.84), CGPoint(x: 39.84, y: 29.21)],
    ]


    static let kuwoNote: [[CGPoint]] = [
            [CGPoint(x: 21.38, y: 0.0), CGPoint(x: 18.11, y: 2.57), CGPoint(x: 16.0, y: 3.5), CGPoint(x: 13.67, y: 3.97), CGPoint(x: 11.8, y: 5.61), CGPoint(x: 11.33, y: 7.71), CGPoint(x: 12.03, y: 9.58), CGPoint(x: 19.04, y: 16.59), CGPoint(x: 19.74, y: 18.22), CGPoint(x: 19.28, y: 20.09), CGPoint(x: 16.47, y: 23.36), CGPoint(x: 15.54, y: 25.47), CGPoint(x: 15.54, y: 28.27), CGPoint(x: 16.0, y: 29.67), CGPoint(x: 16.94, y: 31.07), CGPoint(x: 18.34, y: 32.24), CGPoint(x: 20.68, y: 33.18), CGPoint(x: 22.78, y: 33.18), CGPoint(x: 25.12, y: 32.24), CGPoint(x: 27.22, y: 30.37), CGPoint(x: 28.86, y: 27.34), CGPoint(x: 29.09, y: 25.0), CGPoint(x: 28.62, y: 22.9), CGPoint(x: 27.45, y: 20.79), CGPoint(x: 18.11, y: 11.45), CGPoint(x: 18.11, y: 10.98), CGPoint(x: 18.81, y: 10.28), CGPoint(x: 19.98, y: 9.81), CGPoint(x: 21.61, y: 8.18), CGPoint(x: 22.78, y: 6.07), CGPoint(x: 23.01, y: 2.34), CGPoint(x: 22.31, y: 0.23)],
    ]
}


private enum BrandColor {
    static let kuwoOrange = Color(red: 1.00, green: 0.478, blue: 0.200)
    static let kuwoBlue = Color(red: 0.161, green: 0.714, blue: 0.961)
    static let neteaseRed = Color(red: 1.00, green: 0.302, blue: 0.302)
}


struct ChartPlatformMark: View {

    enum Brand {
        case kuwo
        case netease
    }

    let brand: Brand
    var size: CGFloat = 96

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(Tokens.Palette.paperElevated)

            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.02)],
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)

            mark

                .frame(width: size * 0.78, height: size * 0.78)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var tint: Color {
        switch brand {
        case .kuwo: return BrandColor.kuwoOrange
        case .netease: return BrandColor.neteaseRed
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch brand {
        case .kuwo:
            ZStack {
                BrandMarkRingShape()
                    .stroke(BrandColor.kuwoOrange,
                            lineWidth: BrandMark.kuwoRingThickness / 100 * size * 0.78)
                BrandMarkShape(polygons: BrandMark.kuwoK)
                    .fill(BrandColor.kuwoOrange)
                BrandMarkShape(polygons: BrandMark.kuwoNote)
                    .fill(BrandColor.kuwoBlue)
            }
        case .netease:
            BrandMarkShape(polygons: BrandMark.netease)
                .fill(BrandColor.neteaseRed, style: FillStyle(eoFill: true))
        }
    }
}


private struct BrandMarkShape: Shape {

    let polygons: [[CGPoint]]

    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        var path = Path()
        for poly in polygons where poly.count >= 3 {
            path.addCatmullRomClosed(poly.map { CGPoint(x: $0.x * s, y: $0.y * s) })
        }
        return path
    }
}


private struct BrandMarkRingShape: Shape {

    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        let cx = BrandMark.kuwoRingCX * s
        let cy = BrandMark.kuwoRingCY * s
        let rx = BrandMark.kuwoRingRX * s
        let ry = BrandMark.kuwoRingRY * s
        var path = Path()
        path.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
        return path
    }
}

private extension Path {



    mutating func addCatmullRomClosed(_ pts: [CGPoint]) {
        guard pts.count >= 3 else { return }
        let n = pts.count
        move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n]
            let p1 = pts[i]
            let p2 = pts[(i + 1) % n]
            let p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            addCurve(to: p2, control1: c1, control2: c2)
        }
        closeSubpath()
    }
}

extension View {

    func stickySectionBackground() -> some View {
        background(Tokens.Palette.paper)
    }









    func nowPlayingLocator(_ locator: SongLocator,
                           current: Song?,
                           songs: [Song],
                           proxy: ScrollViewProxy) -> some View {
        self
            .locateToast(locator.toast)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    LocateNowPlayingButton {
                        locator.locate(current: current, songs: songs, proxy: proxy)
                    }
                }
            }
    }
}

















struct SongCollectionScaffold<Header: View, Content: View>: View {

    @Binding var search: ListSearchState
    let locator: SongLocator

    let locateSongs: [Song]

    let current: Song?

    var clearsSearchOnDisappear: Bool = true

    /// 页头 + 本页搜索：放在滚动内容的**第一块**，随列表滚走。
    /// 不能放进 List 的段头：段头是 CollectionView 的辅助视图，行一变化就被重新配置，
    /// TextField 会丢第一响应者（2026-12-12 S02 根因；B 站页已用同款结构，焦点稳定）。
    @ViewBuilder var header: () -> Header

    @ViewBuilder var list: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    header()
                    list()
                }
            }
            .readableWidth()
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .nowPlayingLocator(locator, current: current, songs: locateSongs, proxy: proxy)
        }
        .onDisappear {
            if clearsSearchOnDisappear { search.clear() }
        }
    }
}





struct ListNoMatchRow: View {

    let query: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("没有匹配「\(query.trimmingCharacters(in: .whitespacesAndNewlines))」的歌")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Haptics.trackChange()
                onClear()
            } label: {
                Text("清除搜索")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: 34)
                    .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.12)))
                    .foregroundStyle(Tokens.Palette.vermilion)
            }
            .buttonStyle(.press)
            .accessibilityHint("清空搜索词，恢复整页列表")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.xl)
        .accessibilityElement(children: .contain)
    }
}

import SwiftUI
import UIKit





extension View {

    func paperBackground() -> some View {
        background(Tokens.Palette.paper.ignoresSafeArea())
    }
}




struct SongArtwork: View {
    let song: Song
    var size: CGFloat = Tokens.Size.songRowArtwork
    var radius: CGFloat = Tokens.Radius.artworkSmall

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: coverKey) { await load() }
    }










    private var coverKey: String {
        let local = DownloadManager.shared.rowFacts[song.id]?.coverPath ?? ""
        return "\(song.id)#\(song.coverRevision)#\(song.picURL ?? "-")#\(local)"
    }













    private func load() async {

        PerfProbe.noteArtwork()


        if let local = DownloadManager.shared.localCoverURL(for: song),
           let img = await CoverImageCache.shared.image(forFile: local) {
            guard !Task.isCancelled else { return }
            image = img
            return
        }
        let loaded = await CoverImageCache.shared.image(for: song)
        guard !Task.isCancelled else { return }
        image = loaded
    }

    private var placeholder: some View {
        ZStack {
            Tokens.Palette.paperElevated
            Image(systemName: "music.note")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
    }
}








struct SongRow: View {
    let song: Song
    var showsFavorite = false
    var isFavorite = false
    var onFavorite: (() -> Void)?
    var subtitle: String?


    var badge: String? = nil



    var leadingRank: Int?


    var isSelected: Bool? = nil

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(isSelected ? Tokens.Palette.vermilion : Color.secondary.opacity(0.5))
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
            if let leadingRank {



                Text(String(format: "%02d", leadingRank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(leadingRank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)
            }

            SongArtwork(song: song)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(song.name)
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .layoutPriority(1)
                    if let badge {
                        OriginalBadge(text: badge)
                    }
                }
                Text(subtitle ?? secondaryText)
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Tokens.Spacing.xs)





            HStack(spacing: Tokens.Spacing.xs) {
                PlatformChip(platform: song.platform)
                Text(song.durationText)
                    .font(FontRole.metadata)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .frame(minWidth: 36, alignment: .trailing)
                if showsFavorite, let onFavorite {
                    Button(action: onFavorite) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(isFavorite ? Tokens.Palette.vermilion : Color.secondary)


                            .symbolEffect(.bounce, value: isFavorite)
                            .minimumTapTarget()
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(isFavorite ? "取消收藏" : "收藏")
                }
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }

        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.vertical, Tokens.Spacing.xxs)
        .padding(.horizontal, Tokens.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(song.name)，\(badge.map { "\($0)，" } ?? "")\(song.singer)，\(song.durationText)")
        .accessibilityHint(isSelected == nil ? "轻点播放" : (isSelected == true ? "轻点取消选择" : "轻点选择"))
    }

    private var secondaryText: String {
        song.album.isEmpty ? song.singer : "\(song.singer) · \(song.album)"
    }
}





private struct OriginalBadge: View {
    let text: String

    private var isOriginal: Bool { text == "原唱" }

    private var tint: Color {
        isOriginal ? Tokens.Palette.vermilion : Color.secondary
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}





struct PlatformChip: View {
    let platform: MusicPlatform

    var body: some View {
        Text(platform.shortName)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(Color.primary.opacity(0.05))
            )
            .overlay(
                Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
            .foregroundStyle(.secondary)
    }
}




struct StatusLine: View {
    enum Kind {
        case progress(String)
        case switching(String)
        case error(String)
        case info(String)
    }

    let kind: Kind

    var body: some View {
        HStack(spacing: 6) {
            switch kind {
            case .progress(let text):
                ProgressView().scaleEffect(0.6)
                body(text, color: .secondary)
            case .switching(let text):
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                body(text, color: .secondary)
            case .error(let text):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                body(text, color: .orange)
            case .info(let text):
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                body(text, color: .secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 18)
        .accessibilityElement(children: .combine)
    }

    private func body(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}




struct PlatformStatusRow: View {
    let results: [SearchService.PlatformResult]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Text(" · ")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                HStack(spacing: 3) {
                    Text(item.platform.shortName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(item.failed || item.songs.isEmpty ? Color.secondary : Color.primary)
                    if item.failed {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.orange)
                        Text("超时")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if item.songs.isEmpty {
                        Text("暂无")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text("\(item.songs.count)")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var ordered: [SearchService.PlatformResult] {
        results
    }

    private var accessibilityText: String {
        ordered.map { item in
            if item.failed { return "\(item.platform.shortName)超时" }
            if item.songs.isEmpty { return "\(item.platform.shortName)无结果" }
            return "\(item.platform.shortName)\(item.songs.count)条"
        }.joined(separator: "，")
    }
}




struct MediaCard: View {
    let title: String
    let subtitle: String
    var artwork: AnyView? = nil
    var size: CGFloat = 160
    var onTap: (() -> Void)?

    var body: some View {


        Button {
            onTap?()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let artwork {
                        artwork
                    } else {
                        ZStack {
                            Tokens.Palette.paperElevated
                            Image(systemName: "music.note")
                                .font(.title3)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.top, Tokens.Spacing.xs)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(width: size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressSubtle)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}



struct EmptyStateView: View {
    let title: String
    let systemImage: String
    var description: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let description {
                Text(description)
            }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
            }
        }
    }
}


struct SkeletonRows: View {
    var count = 5

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: Tokens.Spacing.s) {
                    RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: Tokens.Size.songRowArtwork, height: Tokens.Size.songRowArtwork)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.08))
                            .frame(height: 12).frame(maxWidth: 160, alignment: .leading)
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.05))
                            .frame(height: 10).frame(maxWidth: 110, alignment: .leading)
                    }
                    Spacer()
                }
                .frame(height: Tokens.Size.songRowHeight)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        }
        .accessibilityHidden(true)
    }
}







struct ToastView: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Tokens.Palette.paper)
            .padding(.horizontal, Tokens.Spacing.m)
            .padding(.vertical, Tokens.Spacing.xs)
            .background(Capsule().fill(Color.primary.opacity(0.86)))
            .padding(.bottom, Tokens.Size.miniPlayerHeight + Tokens.Spacing.m)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .accessibilityAddTraits(.isStaticText)
    }
}




struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(FontRole.sectionTitle)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.footnote)
                    .foregroundStyle(Tokens.Palette.vermilion)
                    .lineLimit(1)

                    .fixedSize(horizontal: true, vertical: false)
                    .buttonStyle(.press)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }
}


struct PendingFeatureRow: View {
    let title: String
    let note: String

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "clock.badge.questionmark")
                .foregroundStyle(.tertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(FontRole.songTitle)
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(FontRole.metadata)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
        }
        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityElement(children: .combine)
    }
}





















struct PressFeedbackButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    var dim: Double = 0.78

    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: scale, dim: dim, isRow: false) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == PressFeedbackButtonStyle {

    static var press: PressFeedbackButtonStyle { PressFeedbackButtonStyle() }

    static var pressSubtle: PressFeedbackButtonStyle {
        PressFeedbackButtonStyle(scale: 0.985, dim: 0.92)
    }
}





struct RowPressButtonStyle: ButtonStyle {

    var highlight: Double = 0.30
    var cornerRadius: CGFloat = 0
    var handsOffToPage: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: 1, dim: 1, isRow: true) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == RowPressButtonStyle {

    static var rowPress: RowPressButtonStyle { RowPressButtonStyle() }

    static var rowPressToPage: RowPressButtonStyle { RowPressButtonStyle() }
}









private struct PressFeedbackSurface<Content: View>: View {
    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    let isRow: Bool
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    @State private var washProgress: Double = 0

    @State private var washAlpha: Double = 0
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?
    @State private var expandTask: Task<Void, Never>?

    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.content = content()
    }

    var body: some View {
        content
            .background {
                if isRow { rowWash }
            }
            .scaleEffect(!isRow && !reduceMotion && shown ? scale : 1)
            .opacity(!isRow && shown ? (reduceMotion ? min(dim, 0.7) : dim) : 1)




            .background {
                if isRow {
                    ScrollTouchFix().frame(width: 1, height: 1)
                }
            }
            .onAppear {
                if isPressed {
                    if isRow {
                        washProgress = 1
                        washAlpha = PressTiming.washAlphaTap
                    } else {
                        shown = true
                    }
                }
            }
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if isRow {
                    handleRowPress(pressed)
                } else if pressed {
                    pressedAt = Date()
                    withAnimation(Tokens.Motion.pressDown) { shown = true }
                } else {
                    let elapsed = Date().timeIntervalSince(pressedAt)
                    let remain = max(0, PressTiming.minVisible - elapsed)
                    releaseTask = Task { @MainActor in
                        if remain > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(remain * 1_000_000_000))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation(Tokens.Motion.pressUp) { shown = false }
                    }
                }
            }
    }






    private func handleRowPress(_ pressed: Bool) {
        if pressed {
            pressedAt = Date()
            expandTask?.cancel()



            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                washProgress = 0
                washAlpha = 0
            }

            expandTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled else { return }


                withAnimation(.easeInOut(duration: PressTiming.washExpand)) {
                    washProgress = 1
                }
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                        washAlpha = PressTiming.washAlphaTap
                    }
                }
            }
            return
        }


        let elapsed = Date().timeIntervalSince(pressedAt)
        let wait = max(0, PressTiming.washSettled - elapsed)
        releaseTask = Task { @MainActor in
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.easeOut(duration: PressTiming.tapFade)) {
                washAlpha = 0
            }
        }
    }

    @ViewBuilder private var rowWash: some View {



        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: reduceMotion
                            ? 1
                            : PressTiming.washStartWidth
                                + (1 - PressTiming.washStartWidth) * washProgress,
                         y: 1,
                         anchor: .center)
            .opacity(washAlpha)
            .allowsHitTesting(false)
    }
}

















struct TapFlashBand: View {

    @State private var progress: CGFloat = 0
    @State private var alpha: Double = 0

    var body: some View {
        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: CGFloat(PressTiming.washStartWidth)
                            + (1 - CGFloat(PressTiming.washStartWidth)) * progress,
                         y: 1, anchor: .center)
            .opacity(alpha)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeInOut(duration: PressTiming.washExpand)) { progress = 1 }
                withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                    alpha = PressTiming.washAlphaTap
                }
                withAnimation(.easeOut(duration: PressTiming.tapFade)
                                .delay(PressTiming.washExpand + 0.04)) { alpha = 0 }
            }
    }
}









final class RowTapFlash: ObservableObject {

    static let shared = RowTapFlash()


    @Published private(set) var rowID: String?

    @Published private(set) var token = 0

    private var latest = 0

    private init() {}

    func flash(_ id: String) {
        token &+= 1
        latest = token
        rowID = id
        let stamp = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { [weak self] in
            guard let self, self.latest == stamp else { return }
            self.rowID = nil
        }
    }
}

private struct TapFlashRowModifier: ViewModifier {

    let id: String

    @ObservedObject private var flash = RowTapFlash.shared

    func body(content: Content) -> some View {
        content.background {
            if flash.rowID == id {
                TapFlashBand().id(flash.token)
            }
        }
    }
}

extension View {

    func tapFlashRow(_ id: String) -> some View {
        modifier(TapFlashRowModifier(id: id))
    }
}

private struct ScrollTouchFix: UIViewRepresentable {

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DispatchQueue.main.async { apply(from: view) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        apply(from: uiView)
    }

    private func apply(from view: UIView) {
        var node = view.superview
        while let current = node {
            if let scroll = current as? UIScrollView {
                if scroll.delaysContentTouches { scroll.delaysContentTouches = false }
                return
            }
            node = current.superview
        }
    }
}












struct TextSegmentedTabs<Option: Hashable>: View {

    let options: [Option]
    let title: (Option) -> String
    @Binding var selection: Option

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var switchAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15)
                     : .spring(response: 0.36, dampingFraction: 0.87)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                if index > 0 {

                    Rectangle()
                        .fill(Color.primary.opacity(0.16))
                        .frame(width: 0.5, height: 13)
                        .padding(.horizontal, 14)
                        .accessibilityHidden(true)
                }
                tab(option)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .contain)
    }

    private func tab(_ option: Option) -> some View {
        let selected = option == selection
        return Button {
            guard !selected else { return }
            Haptics.tabChanged()
            withAnimation(switchAnimation) { selection = option }
        } label: {
            VStack(spacing: 5) {
                Text(title(option))
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Capsule(style: .continuous)
                    .fill(selected ? Tokens.Palette.vermilion : Color.clear)
                    .frame(width: 18, height: 2)
            }
            .padding(.vertical, 3)

            .frame(minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
    }
}

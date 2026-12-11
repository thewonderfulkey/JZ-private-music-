import Observation
import SwiftUI
import UIKit




























@Observable
final class SongLocator {


    private(set) var highlightedSongID: String?

    private(set) var toast: String?

    private var highlightTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var glideTask: Task<Void, Never>?

    func isHighlighted(_ song: Song) -> Bool {
        highlightedSongID == song.id
    }



    @MainActor
    func notice(_ text: String) {
        flashToast(text)
    }






    @MainActor
    func locate(current: Song?, songs: [Song], proxy: ScrollViewProxy) {
        locate(current: current,
               songs: songs,
               rowIDs: nil,
               scroll: { id in proxy.scrollTo(id, anchor: .center) })
    }




    @MainActor
    func locate(current: Song?,
                songs: [Song],
                rowIDs: [String]?,
                scroll: @escaping (String) -> Void) {
        locateCore(current: current, songs: songs) { index, song in
            if let rowIDs, rowIDs.indices.contains(index) {
                scroll(rowIDs[index])
            } else {
                scroll(song.id)
            }
        }
    }




    @MainActor
    func locate(current: Song?,
                songs: [Song],
                rowIDs: [UUID],
                scroll: @escaping (UUID) -> Void) {
        locateCore(current: current, songs: songs) { index, _ in
            guard rowIDs.indices.contains(index) else { return }
            scroll(rowIDs[index])
        }
    }


    @MainActor
    private func locateCore(current: Song?,
                            songs: [Song],
                            scrollTo: @escaping (Int, Song) -> Void) {
        guard let current else {
            flashToast("还没有在播放的歌")
            return
        }
        guard !songs.isEmpty else {

            flashToast("列表还是空的")
            return
        }
        guard let index = ListLocate.index(of: current, in: songs) else {
            flashToast("《\(current.name)》不在这个列表里")
            return
        }

        let song = songs[index]

        highlightTask?.cancel()
        highlightedSongID = song.id
        highlightTask = Task { @MainActor in

            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.45)) {
                self.highlightedSongID = nil
            }
        }


        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement,
                                 argument: "已定位到第 \(index + 1) 首：\(song.name)")
        }

        glide(target: index, songs: songs, scrollTo: scrollTo)
    }


    @MainActor
    private func glide(target index: Int,
                       songs: [Song],
                       scrollTo: @escaping (Int, Song) -> Void) {
        glideTask?.cancel()
        let plan = LocateGlide.plan(target: index, count: songs.count)


        if let jump = plan.jump {
            scrollTo(jump, songs[jump])
        }
        guard plan.animated else { return }



        glideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(LocateGlide.prepMilliseconds) * 1_000_000)
            guard !Task.isCancelled else { return }
            let animation: Animation? = UIAccessibility.isReduceMotionEnabled
                ? nil
                : Tokens.Motion.listLocate
            withAnimation(animation) {
                scrollTo(index, songs[index])
            }
        }
    }

    @MainActor
    private func flashToast(_ text: String) {
        withAnimation(Tokens.Motion.stateChange) { toast = text }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
        }
    }
}








extension View {





    func songListRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }



    func songListSurface() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .listSectionSeparator(.hidden)
            .scrollDismissesKeyboard(.interactively)
    }
}















struct LocateNowPlayingButton: View {

    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "scope")
                    .font(.caption.weight(.semibold))
                Text("定位")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Tokens.Palette.vermilion)
            .padding(.horizontal, Tokens.Spacing.xs)
            .frame(minHeight: 30)
            .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.10)))


            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("定位到正在播放")
        .accessibilityHint("滚到当前播放的那首歌并闪一下；不在本列表会提示")
    }
}



extension View {





    func locatedFlash(active: Bool) -> some View {
        modifier(LocatedFlash(active: active))
    }


    func locateToast(_ text: String?) -> some View {
        overlay(alignment: .bottom) {
            if let text {
                ToastView(text: text)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }
}

private struct LocatedFlash: ViewModifier {

    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                    .fill(Tokens.Palette.vermilion.opacity(active ? 0.14 : 0))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Tokens.Palette.vermilion.opacity(active ? 0.95 : 0))
                            .frame(width: 3)
                            .padding(.vertical, Tokens.Spacing.s)
                    }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Tokens.Motion.stateChange,
                       value: active)
    }
}

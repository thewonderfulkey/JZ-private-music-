import Foundation
import Observation
import SwiftUI
import UIKit // gate-g02-ok 仅用于 VoiceOver 定位播报与 Reduce Motion 读取（旧版 SongLocator 同款；不碰业务/网络/文件）
import JZCore

/// 底部轻提示（U19；旧版 `ToastView`）：主文字色 86% 胶囊 + 纸色字；不拦截触摸。
public struct JZToast: View {
    private let text: String

    public init(text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(Typography.caption.weight(.medium))
            .foregroundStyle(Palette.background)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.xs)
            .background(Capsule().fill(Palette.primaryText.opacity(0.86)))
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct JZToastModifier: ViewModifier {
    let text: String?
    let bottomPadding: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let text {
                    JZToast(text: text)
                        .padding(.bottom, bottomPadding)
                        .padding(.horizontal, Spacing.l)
                        .transition(reduceMotion ? .opacity
                                                 : .opacity.combined(with: .move(edge: .bottom)))
                        .accessibilityIdentifier("toast")
                }
            }
            .animation(reduceMotion ? .easeOut(duration: MotionPolicies.stateChangeDuration)
                                    : .easeInOut(duration: MotionPolicies.stateChangeDuration),
                       value: text)
    }
}

private struct JZLocatedFlashModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(Palette.accent.opacity(active ? 0.14 : 0))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Palette.accent.opacity(active ? 0.95 : 0))
                            .frame(width: 3)
                            .padding(.vertical, Spacing.s)
                    }
            }
            .animation(reduceMotion
                       ? .easeOut(duration: MotionPolicies.reduceMotionFade)
                       : .easeInOut(duration: active ? MotionPolicies.stateChangeDuration
                                                     : MotionPolicies.locateFlashFade),
                       value: active)
    }
}

public extension View {
    /// 底部 Toast（`text == nil` 隐藏；旧版 2.4s/1.8s 计时由调用方给；Reduce Motion 只淡入淡出）。
    func jzToast(_ text: String?, bottomPadding: CGFloat = 0) -> some View {
        modifier(JZToastModifier(text: text, bottomPadding: bottomPadding))
    }

    /// 定位高亮（旧版 `LocatedFlash`）：朱砂 14% 圆角底 + 左 3pt 竖条；1.6s 后 0.45s 淡出。
    func jzLocatedFlash(active: Bool) -> some View {
        modifier(JZLocatedFlashModifier(active: active))
    }
}

/// 列表「定位当前播放」的状态机（U53；旧版 `SongLocator` 同款，全项目一套）：
/// - 解析只走 `JZCore.ListLocate`（空列表 / 无当前曲 / 不在可见列 → 提示；在列 → 定位）；
/// - 成功：高亮 1.6s（0.45s 淡出）+ 先跳到目标前 7 行、24ms 后 0.38s 滑到目标 + VoiceOver 播报；
/// - 失败：底部 Toast 1.8s。页面只负责给「全部列 / 可见列 / 当前曲 / 按索引滚动」四样。
@MainActor
@Observable
public final class JZListLocator {
    public private(set) var highlightedID: TrackID?
    public private(set) var toast: String?

    @ObservationIgnored private var highlightTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var glideTask: Task<Void, Never>?

    public init() {}

    public func isHighlighted(_ id: TrackID) -> Bool {
        highlightedID == id
    }

    /// 返回 true = 已高亮并滚动；false = 已用 Toast 提示原因。
    @discardableResult
    public func locate(all: [DisplayedTrack],
                       visible: [DisplayedTrack],
                       current: DisplayedTrack?,
                       scroll: @escaping (Int) -> Void) -> Bool {
        switch ListLocate.resolve(all: all, visible: visible, current: current) {
        case .message(let text):
            showToast(text, seconds: MotionPolicies.toastLocateSeconds)
            return false
        case .scroll(let id):
            guard let index = visible.firstIndex(where: { $0.id == id }) else { return false }
            glide(to: index, tracks: visible, scroll: scroll)
            return true
        }
    }

    /// 可复用的轻提示（定位失败 1.8s；其它来源可传自己的时长）。
    public func showToast(_ text: String, seconds: Double) {
        toastTask?.cancel()
        toast = text
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            toast = nil
        }
    }

    private func glide(to index: Int, tracks: [DisplayedTrack], scroll: @escaping (Int) -> Void) {
        guard tracks.indices.contains(index) else { return }
        let track = tracks[index]
        highlightTask?.cancel()
        highlightedID = track.id
        highlightTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(MotionPolicies.locateFlashHold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            highlightedID = nil
        }
        UIAccessibility.post(notification: .announcement,
                             argument: "已定位到第 \(index + 1) 首：\(track.title)")

        glideTask?.cancel()
        let plan = ListLocate.glidePlan(target: index, count: tracks.count)
        let animated = !UIAccessibility.isReduceMotionEnabled
        if let jump = plan.jump {
            scroll(jump)
        }
        if plan.animated {
            glideTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(MotionPolicies.locatePrepMilliseconds) * 1_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(animated ? .smooth(duration: MotionPolicies.locateDuration) : nil) {
                    scroll(index)
                }
            }
        } else if plan.jump == nil {
            withAnimation(animated ? .smooth(duration: MotionPolicies.locateDuration) : nil) {
                scroll(index)
            }
        }
    }
}

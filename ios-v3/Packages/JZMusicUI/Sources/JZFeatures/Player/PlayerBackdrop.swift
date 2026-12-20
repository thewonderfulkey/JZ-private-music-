import SwiftUI
import JZCore
import JZUI

/// 播放页深色沉浸背景（固定深色，不跟随外观）：
/// 封面大图放大 1.2 → `blur(p.backdropBlur)` → opacity 0.85 → 三停黑渐变（顶 0.30 / 中 0.10 / 底 0.82）；
/// 无封面/无图时用深色渐变 + 轻纹理占位（不出现白底）。
@MainActor
struct PlayerBackdrop: View {
    let coverURL: String?
    let tuning: PlayerVisualTuning

    var body: some View {
        ZStack {
            Color.black
            if coverURL != nil {
                RemoteImage(urlString: coverURL, contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(PlayerLayout.backdropScale)
                    .blur(radius: CGFloat(tuning.backdropBlur))
                    .opacity(PlayerLayout.backdropCoverOpacity)
            } else {
                fallbackTexture
            }
            dimGradient
        }
        .ignoresSafeArea()
        .clipped()
    }

    /// 无封面占位：深色径向渐变 + 一点朱砂暖光（轻纹理），不是白底。
    private var fallbackTexture: some View {
        ZStack {
            RadialGradient(colors: [Color.white.opacity(0.10), Color.black.opacity(0)],
                           center: .top, startRadius: 8, endRadius: 420)
            RadialGradient(colors: [Palette.accent.opacity(0.16), Color.black.opacity(0)],
                           center: .bottomTrailing, startRadius: 8, endRadius: 360)
        }
    }

    private var dimGradient: some View {
        LinearGradient(
            colors: [Color.black.opacity(tuning.backdropDimTop),
                     Color.black.opacity(PlayerLayout.backdropMidDim),
                     Color.black.opacity(tuning.backdropDimBottom)],
            startPoint: .top,
            endPoint: .bottom)
    }
}

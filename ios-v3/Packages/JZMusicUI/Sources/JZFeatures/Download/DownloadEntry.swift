import SwiftUI
import UniformTypeIdentifiers
import JZCore
import JZUI

public extension View {
    /// 下载面板覆盖层（ZStack overlay，不是 sheet）：挂在根视图上，四入口共用；
    /// 同时承接保存位置目录选择（`.fileImporter` → `DownloadModel.setSaveLocation`）。
    /// `isEnabled=false` 用于「播放页全屏 cover 打开时」：那一层由 player 自己挂，
    /// 否则同一面板会同时出现在两棵视图树上（XCUITest 会报重复元素）。
    func downloadOverlay(model: DownloadModel, isEnabled: Bool = true) -> some View {
        DownloadOverlayContainer(model: model, isEnabled: isEnabled, content: self)
    }

    /// 只有面板、没有目录选择：给全屏 cover 里的页面用（根层 overlay 被 cover 挡住）。
    func downloadPanelOverlay(model: DownloadModel) -> some View {
        DownloadPanelContainer(model: model, content: self)
    }
}

private struct DownloadPanelContainer<Content: View>: View {
    let model: DownloadModel
    let content: Content

    var body: some View {
        content
            .overlay {
                DownloadPanelLayer(model: model)
            }
    }
}

private struct DownloadOverlayContainer<Content: View>: View {
    @Bindable var model: DownloadModel
    let isEnabled: Bool
    let content: Content

    var body: some View {
        content
            .overlay {
                DownloadPanelLayer(model: model, isEnabled: isEnabled)
            }
            .fileImporter(isPresented: $model.isPickingFolder,
                          allowedContentTypes: [.folder]) { result in
                switch result {
                case .success(let url):
                    Task { await model.setSaveLocation(url: url) }
                case .failure:
                    model.alert = .saveLocationFailed
                }
            }
    }
}

/// 底部 overlay 的呈现/收起（U60）：层常驻，内部按 `isShown` 条件插入遮罩与面板并挂过渡。
/// - 正常：遮罩淡入淡出 + 卡片自底部 spring（复用 `MotionPolicies.panelSwap*`）；
/// - Reduce Motion：只淡入淡出（`MotionPolicies.reduceMotionFade`），无位移、无 spring。
@MainActor
private struct DownloadPanelLayer: View {
    let model: DownloadModel
    let isEnabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: DownloadModel, isEnabled: Bool = true) {
        self.model = model
        self.isEnabled = isEnabled
    }

    private var isShown: Bool { isEnabled && model.isPanelPresented }

    var body: some View {
        // 2026-12-29 老板口径（第二次修订，对齐多歌手选择弹层 PlayerArtistSheet）：
        // 半遮盖——上方页面保留但被 0.45 遮罩压暗（仍有“这还是播放页”的上下文），
        // 下方是全宽贴底、完全不透明的面板（面板区域内看不到后面的控件）；
        // 面板不在左右/底部留空，点空白（遮罩）仍可关闭。
        ZStack(alignment: .bottom) {
            if isShown {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { model.closePanel() }
                    .transition(.opacity)
            }
            if isShown {
                DownloadPanel(model: model)
                    .frame(maxWidth: .infinity)
                    .transition(cardTransition)
            }
        }
        .animation(reduceMotion ? reducedMotionAnimation : panelAnimation, value: isShown)
        .allowsHitTesting(isShown)
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    private var panelAnimation: Animation {
        .spring(response: MotionPolicies.panelSwapResponse,
                dampingFraction: MotionPolicies.panelSwapDamping)
    }

    private var reducedMotionAnimation: Animation {
        .easeOut(duration: MotionPolicies.reduceMotionFade)
    }
}

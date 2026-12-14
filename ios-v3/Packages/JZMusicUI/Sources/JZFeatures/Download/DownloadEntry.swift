import SwiftUI
import UniformTypeIdentifiers
import JZCore
import JZDomain
import JZUI

public extension View {
    /// 下载面板覆盖层（ZStack overlay，不是 sheet）：挂在根视图上，四入口共用；
    /// 同时承接保存位置目录选择（`.fileImporter` → `DownloadModel.setSaveLocation`）。
    func downloadOverlay(model: DownloadModel) -> some View {
        DownloadOverlayContainer(model: model, content: self)
    }

    /// 只有面板、没有目录选择：给全屏 cover 里的页面用（根层 overlay 会被 cover 挡住）。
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
                if model.isPanelPresented {
                    DownloadPanelPresentation(model: model)
                }
            }
    }
}

private struct DownloadOverlayContainer<Content: View>: View {
    @Bindable var model: DownloadModel
    let content: Content

    var body: some View {
        content
            .overlay {
                if model.isPanelPresented {
                    DownloadPanelPresentation(model: model)
                }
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

private struct DownloadPanelPresentation: View {
    let model: DownloadModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { model.closePanel() }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                DownloadPanel(model: model)
                    .padding(.horizontal, Spacing.l)
                    .padding(.bottom, Spacing.l)
            }
        }
    }
}

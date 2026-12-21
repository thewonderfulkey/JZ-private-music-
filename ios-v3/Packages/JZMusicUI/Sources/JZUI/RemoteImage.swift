import SwiftUI
import UIKit // gate-g02-ok 仅用于把已下载图片字节解码为 UIImage 显示（不碰网络/文件/业务）
import JZCore

private struct RemoteImageLoaderKey: EnvironmentKey {
    static let defaultValue: (any RemoteImageLoading)? = nil
}

public extension EnvironmentValues {
    /// 远程图片加载端口：由 App 根层注入一次，`RemoteImage` 只读它。
    var remoteImageLoader: (any RemoteImageLoading)? {
        get { self[RemoteImageLoaderKey.self] }
        set { self[RemoteImageLoaderKey.self] = newValue }
    }
}

public extension View {
    /// 注入远程图片加载器；未注入时 `RemoteImage` 只显示占位，不发请求、不崩。
    func remoteImageLoader(_ loader: (any RemoteImageLoading)?) -> some View {
        environment(\.remoteImageLoader, loader)
    }
}

/// 统一远程图片视图（FR-HOME-009 前置）：封面/头像/歌单图只走这里。
/// 只消费 `RemoteImageLoading` 端口；不在视图里拼 URL、开网络、读文件或写存储。
/// M8-6 T7：`urlString` 可为 http(s) 或本地封面旁车路径（`Download/Cover/...`、`file://`、绝对路径）；
/// `onFailure` 供 `TrackArtwork` 在直读失败时降级到 `CoverResolver`（未注入时不回调、不重试）。
@MainActor
public struct RemoteImage: View {
    private let urlString: String?
    private let identifier: String?
    private let contentMode: ContentMode
    private let maxPixel: Int
    private let onFailure: (() -> Void)?

    @Environment(\.remoteImageLoader) private var loader
    @State private var state: LoadState = .idle

    /// `maxPixel` 默认沿用 `ImagePolicy.defaultMaxPixel`；Banner 传 `BannerRules.maxPixel`（1400）。
    public init(urlString: String?,
                identifier: String? = nil,
                contentMode: ContentMode = .fill,
                maxPixel: Int = ImagePolicy.defaultMaxPixel,
                onFailure: (() -> Void)? = nil) {
        self.urlString = urlString
        self.identifier = identifier
        self.contentMode = contentMode
        self.maxPixel = maxPixel
        self.onFailure = onFailure
    }

    public var body: some View {
        identifierApplied
            .task(id: "\(urlString ?? "")#\(maxPixel)") { await loadIfNeeded() }
    }

    @ViewBuilder
    private var identifierApplied: some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loaded(let image, _):
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
                .clipped()
        case .idle, .loading, .failed:
            placeholder
        }
    }

    /// 加载中/失败占位：`Palette.surface` 底 + 音符符号；不闪白、不崩、不自动重试。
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

    private func loadIfNeeded() async {
        let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty else {
            state = .idle
            return
        }
        guard let source = ImagePolicy.source(for: raw) else {
            state = .failed
            if !Task.isCancelled { onFailure?() }
            return
        }
        let normalized = source.urlString
        if case .loaded(_, let loadedURL) = state, loadedURL == normalized {
            return
        }
        guard let loader else {
            state = .idle
            return
        }
        state = .loading
        let result = await loader.load(urlString: normalized, maxPixel: maxPixel)
        guard !Task.isCancelled else { return }
        switch result {
        case .data(let data):
            if let image = UIImage(data: data) {
                state = .loaded(image, normalized)
            } else {
                state = .failed
                onFailure?()
            }
        case .failed:
            state = .failed
            onFailure?()
        }
    }

    private enum LoadState {
        case idle
        case loading
        case loaded(UIImage, String)
        case failed
    }
}

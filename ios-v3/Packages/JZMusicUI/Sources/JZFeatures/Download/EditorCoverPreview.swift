import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import JZUI

/// 编辑页 72pt 封面预览（U59；旧版 `SongMetadataEditor.coverPreview` 同尺寸）。
///
/// - 已选新封面：`coverData` 只在内存里解码成 `CGImage`（ImageIO；不读文件/不联网/不引 UIKit），带 EXIF 方向；
/// - 未选：走统一 `RemoteImage(track.coverURL)`；取不到时由 `RemoteImage` 自带音符占位；
/// - 预览只读、纯装饰：状态由 `editor.cover.state` 朗读，预览不进无障碍树。
@MainActor
struct EditorCoverPreview: View {
    let urlString: String?
    let data: Data?

    var body: some View {
        ZStack {
            RemoteImage(urlString: data == nil ? urlString : nil, contentMode: .fill)
            if let data, let decoded = CoverDataImage.decode(data) {
                Image(decorative: decoded.image, scale: 1, orientation: decoded.orientation)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: EditorCoverMetrics.side, height: EditorCoverMetrics.side)
        .clipShape(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous))
        .accessibilityHidden(true)
    }
}

private enum EditorCoverMetrics {
    static let side: CGFloat = 72
}

/// 内存封面字节 → CGImage + 方向（只解码相册选中的字节，不做任何 I/O）。
private enum CoverDataImage {
    static func decode(_ data: Data) -> (image: CGImage, orientation: Image.Orientation)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        return (image, orientation(properties?[kCGImagePropertyOrientation] as? Int))
    }

    /// EXIF 1–8 → SwiftUI `Image.Orientation`（与 `UIImage(data:)` 显示方向一致）。
    private static func orientation(_ raw: Int?) -> Image.Orientation {
        switch raw {
        case 2: return .upMirrored
        case 3: return .down
        case 4: return .downMirrored
        case 5: return .leftMirrored
        case 6: return .right
        case 7: return .rightMirrored
        case 8: return .left
        default: return .up
        }
    }
}

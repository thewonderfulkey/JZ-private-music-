import Foundation

/// 封面字节的类型判断（MP3 APIC / FLAC PICTURE / MP4 covr 三处共用一份）。
enum TagImage {
    static func isPNG(_ data: Data) -> Bool {
        data.prefix(4).elementsEqual([0x89, 0x50, 0x4E, 0x47])
    }

    static func isJPEG(_ data: Data) -> Bool {
        data.prefix(3).elementsEqual([0xFF, 0xD8, 0xFF])
    }

    static func mimeName(_ data: Data) -> String {
        isPNG(data) ? "image/png" : "image/jpeg"
    }

    /// MP4 `data` atom 的 type 字段：13 = JPEG，14 = PNG。
    static func m4aTypeCode(_ data: Data) -> Int {
        isPNG(data) ? 14 : 13
    }
}

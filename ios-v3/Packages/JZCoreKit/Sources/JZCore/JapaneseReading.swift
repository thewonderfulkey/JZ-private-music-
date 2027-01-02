import Foundation
#if os(iOS) || os(macOS)
import CoreFoundation
#endif

/// T127：日文汉字名的系统词典读音 → 拉丁转写（唯一入口）。
/// iOS/macOS 自带日文词法词典（CFStringTokenizer），不打包词典、不联网；
/// Linux（swift-corelibs-foundation）没有该词典 → 返回空，调用方保持现有 `.toLatin` 行为。
public enum JapaneseReading {
    /// 规范化后的拉丁读音词数组（小写、去变音、只留字母数字）；读不出时返回空数组。
    public static func latinWords(_ raw: String) -> [String] {
        guard let text = transcribe(raw) else { return [] }
        let plain = (text.applyingTransform(.stripDiacritics, reverse: false) ?? text).lowercased()
        return plain.split { !($0.isLetter || $0.isNumber) }.map(String.init).filter { !$0.isEmpty }
    }

    /// 整名读音（词数组连写，不含空格；读不出返回 nil）——供 `IdentityEngine` 做跨文字
    /// 「日文读音 ↔ 拉丁官方写法」的紧近似（系统词典按词典切词，专有名词常切得比名字边界碎）。
    public static func readingCore(_ raw: String) -> String? {
        let joined = latinWords(raw).joined()
        return joined.isEmpty ? nil : joined
    }

    /// 系统日文词典是否可用（Linux 上没有；测试用）。
    public static var isAvailable: Bool {
        #if os(iOS) || os(macOS)
        return true
        #else
        return false
        #endif
    }

    #if os(iOS) || os(macOS)
    private static func transcribe(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains(where: { isJapaneseScript($0) }) else { return nil }
        let cf = trimmed as CFString
        // CFLocaleCreate 在 Swift 里要 CFLocaleIdentifier（新 SDK 是独立类型）；用 Foundation Locale
        // 桥接到 CFLocale（Xcode/Swift 6.4 实测可用），避免依赖那个 typed identifier 的构造方式。
        let locale = Locale(identifier: "ja_JP") as CFLocale
        let length = CFStringGetLength(cf)
        guard let tokenizer = CFStringTokenizerCreate(
            kCFAllocatorDefault, cf, CFRange(location: 0, length: length),
            kCFStringTokenizerUnitWordBoundary, locale) else { return nil }
        var pieces: [String] = []
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            var piece: String?
            if let attribute = CFStringTokenizerCopyCurrentTokenAttribute(
                tokenizer, kCFStringTokenizerAttributeLatinTranscription) {
                piece = attribute as? String
            } else {
                let tokenRange = CFStringTokenizerGetCurrentTokenRange(tokenizer)
                if let substring = CFStringCreateWithSubstring(kCFAllocatorDefault, cf, tokenRange) {
                    piece = substring as String
                }
            }
            guard let piece, !piece.contains(where: { isHan($0) }) else { continue }
            let latin = piece.applyingTransform(.toLatin, reverse: false) ?? piece
            guard !latin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            pieces.append(latin)
        }
        let joined = pieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
    #else
    private static func transcribe(_ raw: String) -> String? { nil }
    #endif

    private static func isJapaneseScript(_ character: Character) -> Bool {
        isHan(character) || character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x309F, 0x30A0...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F:
                return true
            default:
                return false
            }
        }
    }

    private static func isHan(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FA1F:
                return true
            default:
                return false
            }
        }
    }
}

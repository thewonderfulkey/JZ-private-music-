import Foundation

/// 识曲协议解析的共享小工具（只做编码 / JSON 数值取值；不放业务判断）。
enum RecognizeParsingSupport {
    /// RFC 3986 非保留字符编码（与旧版 `APIClient.encode` 一致：仅字母数字与 `-._~` 不编码）。
    static func percentEncode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        if let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) { return encoded }
        var out = ""
        for byte in value.utf8 {
            let plain = (byte >= 48 && byte <= 57) || (byte >= 65 && byte <= 90)
                || (byte >= 97 && byte <= 122) || byte == 45 || byte == 46 || byte == 95 || byte == 126
            if plain {
                out.append(Character(UnicodeScalar(byte)))
            } else {
                out.append(String(format: "%%%02X", byte))
            }
        }
        return out
    }

    /// JSON 数值容错：Int / NSNumber / Double / 数字字符串都接受；其它返回 nil。
    static func intValue(_ raw: Any?) -> Int? {
        guard let raw else { return nil }
        if let value = raw as? Int { return value }
        if let value = raw as? NSNumber {
            let double = value.doubleValue
            let rounded = double.rounded()
            return abs(double - rounded) < 0.000_001 ? Int(rounded) : Int(double)
        }
        if let value = raw as? Double { return Int(value) }
        if let value = raw as? String { return Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    /// `noMatchReason` 这类"数字或字符串都出现过"的字段：缺失 → ""。
    static func stringValue(_ raw: Any?) -> String {
        guard let raw else { return "" }
        if let string = raw as? String { return string.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let number = raw as? NSNumber { return number.stringValue }
        return "\(raw)"
    }
}

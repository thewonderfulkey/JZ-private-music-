import Foundation
import JZCore

/// 网易指纹输入：取最后 `seconds` 秒 8k 单声道 Int16 PCM，转 Float32 LE（`/32768`）再 base64。
/// 纯字节变换；不联网、不落盘（NFR-PRIV-002）。
public enum FingerprintPCM {
    /// - 至少 1 秒 PCM（`sampleRate * 2` 字节），否则 nil；
    /// - 取最后 `min(总长, seconds)` 秒；奇数尾字节丢弃；
    /// - 输出不足 1 秒的 Float32 数据时也返回 nil。
    public static func float32Base64(pcm16: Data,
                                     sampleRate: Int = RecognizePolicies.sampleRate,
                                     seconds: Int = RecognizePolicies.fingerprintWindowSeconds) -> String? {
        guard sampleRate > 0, seconds > 0 else { return nil }
        guard pcm16.count >= sampleRate * 2 else { return nil }

        let totalSamples = pcm16.count / 2
        let wantedSamples = sampleRate * seconds
        let startSample = max(0, totalSamples - wantedSamples)

        var out = Data()
        out.reserveCapacity((totalSamples - startSample) * 4)
        var index = pcm16.startIndex + startSample * 2
        while index + 1 < pcm16.endIndex {
            let low = UInt16(pcm16[index])
            let high = UInt16(pcm16[index + 1])
            let sample = Int16(bitPattern: low | (high << 8))
            var bits = (Float(sample) / 32768).bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { out.append(contentsOf: $0) }
            index += 2
        }

        guard out.count >= sampleRate * 4 else { return nil }
        return out.base64EncodedString()
    }
}

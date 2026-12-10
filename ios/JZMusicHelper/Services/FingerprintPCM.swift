import Foundation








enum FingerprintPCM {

    static let sampleRate = 8_000
    static let windowSeconds = 12


    static func float32Base64(pcm16: Data,
                              sampleRate: Int = FingerprintPCM.sampleRate,
                              seconds: Int = FingerprintPCM.windowSeconds) -> String? {
        guard sampleRate > 0, seconds > 0 else { return nil }
        guard pcm16.count >= sampleRate * 2 else { return nil }

        let total = pcm16.count / 2
        let need = sampleRate * seconds
        let start = max(0, total - need)

        var out = Data()
        out.reserveCapacity((total - start) * 4)
        var index = pcm16.startIndex + start * 2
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


    static func floats(fromBase64 base64: String) -> [Float] {
        guard let data = Data(base64Encoded: base64) else { return [] }
        return stride(from: 0, to: data.count - 3, by: 4).map { offset in
            let bits = UInt32(data[data.startIndex + offset])
                | (UInt32(data[data.startIndex + offset + 1]) << 8)
                | (UInt32(data[data.startIndex + offset + 2]) << 16)
                | (UInt32(data[data.startIndex + offset + 3]) << 24)
            return Float(bitPattern: bits)
        }
    }
}

import Foundation

/// 纯 Swift MD5（酷狗接口签名要它；Linux 上没有 CommonCrypto，所以自己实现）。
public enum Digest {
    public static func md5Hex(_ text: String) -> String {
        md5Hex(Array(text.utf8))
    }

    public static func md5Hex(_ message: [UInt8]) -> String {
        md5(message).map { String(format: "%02x", $0) }.joined()
    }

    public static func md5(_ message: [UInt8]) -> [UInt8] {
        var state: [UInt32] = [0x6745_2301, 0xefcd_ab89, 0x98ba_dcfe, 0x1032_5476]
        var data = message
        let bitLength = UInt64(message.count) * 8
        data.append(0x80)
        while data.count % 64 != 56 {
            data.append(0)
        }
        for shift in stride(from: 0, through: 56, by: 8) {
            data.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
        }

        let shifts: [UInt32] = [
            7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
            5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
            4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
            6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
        ]
        let constants: [UInt32] = (0 ..< 64).map { index in
            let value = abs(sin(Double(index + 1))) * 4_294_967_296.0
            return UInt32(truncatingIfNeeded: UInt64(value))
        }

        var offset = 0
        while offset < data.count {
            var words = [UInt32](repeating: 0, count: 16)
            for index in 0 ..< 16 {
                let base = offset + index * 4
                words[index] = UInt32(data[base])
                    | (UInt32(data[base + 1]) << 8)
                    | (UInt32(data[base + 2]) << 16)
                    | (UInt32(data[base + 3]) << 24)
            }
            var a = state[0]
            var b = state[1]
            var c = state[2]
            var d = state[3]
            for index in 0 ..< 64 {
                var function: UInt32
                var wordIndex: Int
                switch index {
                case 0 ..< 16:
                    function = (b & c) | (~b & d)
                    wordIndex = index
                case 16 ..< 32:
                    function = (d & b) | (~d & c)
                    wordIndex = (5 * index + 1) % 16
                case 32 ..< 48:
                    function = b ^ c ^ d
                    wordIndex = (3 * index + 5) % 16
                default:
                    function = c ^ (b | ~d)
                    wordIndex = (7 * index) % 16
                }
                let sum = a &+ function &+ constants[index] &+ words[wordIndex]
                a = d
                d = c
                c = b
                b = b &+ rotateLeft(sum, by: shifts[index])
            }
            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            offset += 64
        }

        var digest: [UInt8] = []
        digest.reserveCapacity(16)
        for value in state {
            digest.append(UInt8(value & 0xff))
            digest.append(UInt8((value >> 8) & 0xff))
            digest.append(UInt8((value >> 16) & 0xff))
            digest.append(UInt8((value >> 24) & 0xff))
        }
        return digest
    }

    private static func rotateLeft(_ value: UInt32, by shift: UInt32) -> UInt32 {
        (value << shift) | (value >> (32 - shift))
    }
}

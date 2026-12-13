import Foundation

public enum LyricsCrypto {
    private static let krcKey: [UInt8] = [
        0x40, 0x47, 0x61, 0x77, 0x5E, 0x32, 0x74, 0x47,
        0x51, 0x36, 0x31, 0x2D, 0xCE, 0xD2, 0x6E, 0x69,
    ]

    private static let qrcKey: [UInt8] = Array("!@#)(*$%123ZXC!@!@#)(NHL".utf8)

    public static func krcDecrypt(_ cipher: Data) throws(AppFailure) -> Data {
        let bytes = [UInt8](cipher)
        guard bytes.count > LyricsPolicies.krcHeaderBytes else { throw AppFailure.decodeFailed }
        var body = Array(bytes.dropFirst(LyricsPolicies.krcHeaderBytes))
        for index in body.indices {
            body[index] ^= krcKey[index % krcKey.count]
        }
        return try Inflate.decompress(Data(body))
    }

    public static func qrcDecrypt(hex: String) throws(AppFailure) -> Data {
        let bytes = try hexBytes(hex)
        let plain = try tripleDESDecrypt(Data(bytes), key: Data(qrcKey))
        return try Inflate.decompress(plain)
    }

    public static func tripleDESDecrypt(_ data: Data, key: Data) throws(AppFailure) -> Data {
        try tripleDES(data, key: key, encrypting: false)
    }

    public static func tripleDESEncrypt(_ data: Data, key: Data) throws(AppFailure) -> Data {
        try tripleDES(data, key: key, encrypting: true)
    }

    private static func tripleDES(_ data: Data, key: Data, encrypting: Bool) throws(AppFailure) -> Data {
        let keyBytes = [UInt8](key)
        guard keyBytes.count == LyricsPolicies.tripleDESKeyBytes else { throw AppFailure.decodeFailed }
        let bytes = [UInt8](data)
        guard !bytes.isEmpty, bytes.count % LyricsPolicies.tripleDESBlockBytes == 0 else {
            throw AppFailure.decodeFailed
        }
        let schedules = TripleDES.schedules(key: keyBytes, decrypting: !encrypting)
        var output: [UInt8] = []
        output.reserveCapacity(bytes.count)
        var offset = 0
        while offset < bytes.count {
            let block = Array(bytes[offset..<(offset + LyricsPolicies.tripleDESBlockBytes)])
            output.append(contentsOf: TripleDES.crypt(block, schedules))
            offset += LyricsPolicies.tripleDESBlockBytes
        }
        return Data(output)
    }

    private static func hexBytes(_ hex: String) throws(AppFailure) -> [UInt8] {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count % 2 == 0 else { throw AppFailure.decodeFailed }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else {
                throw AppFailure.decodeFailed
            }
            bytes.append(byte)
            index = next
        }
        return bytes
    }
}

private enum TripleDES {
    private static let sbox: [[UInt32]] = [
        [14, 4, 13, 1, 2, 15, 11, 8, 3, 10, 6, 12, 5, 9, 0, 7,
         0, 15, 7, 4, 14, 2, 13, 1, 10, 6, 12, 11, 9, 5, 3, 8,
         4, 1, 14, 8, 13, 6, 2, 11, 15, 12, 9, 7, 3, 10, 5, 0,
         15, 12, 8, 2, 4, 9, 1, 7, 5, 11, 3, 14, 10, 0, 6, 13],
        [15, 1, 8, 14, 6, 11, 3, 4, 9, 7, 2, 13, 12, 0, 5, 10,
         3, 13, 4, 7, 15, 2, 8, 15, 12, 0, 1, 10, 6, 9, 11, 5,
         0, 14, 7, 11, 10, 4, 13, 1, 5, 8, 12, 6, 9, 3, 2, 15,
         13, 8, 10, 1, 3, 15, 4, 2, 11, 6, 7, 12, 0, 5, 14, 9],
        [10, 0, 9, 14, 6, 3, 15, 5, 1, 13, 12, 7, 11, 4, 2, 8,
         13, 7, 0, 9, 3, 4, 6, 10, 2, 8, 5, 14, 12, 11, 15, 1,
         13, 6, 4, 9, 8, 15, 3, 0, 11, 1, 2, 12, 5, 10, 14, 7,
         1, 10, 13, 0, 6, 9, 8, 7, 4, 15, 14, 3, 11, 5, 2, 12],
        [7, 13, 14, 3, 0, 6, 9, 10, 1, 2, 8, 5, 11, 12, 4, 15,
         13, 8, 11, 5, 6, 15, 0, 3, 4, 7, 2, 12, 1, 10, 14, 9,
         10, 6, 9, 0, 12, 11, 7, 13, 15, 1, 3, 14, 5, 2, 8, 4,
         3, 15, 0, 6, 10, 10, 13, 8, 9, 4, 5, 11, 12, 7, 2, 14],
        [2, 12, 4, 1, 7, 10, 11, 6, 8, 5, 3, 15, 13, 0, 14, 9,
         14, 11, 2, 12, 4, 7, 13, 1, 5, 0, 15, 10, 3, 9, 8, 6,
         4, 2, 1, 11, 10, 13, 7, 8, 15, 9, 12, 5, 6, 3, 0, 14,
         11, 8, 12, 7, 1, 14, 2, 13, 6, 15, 0, 9, 10, 4, 5, 3],
        [12, 1, 10, 15, 9, 2, 6, 8, 0, 13, 3, 4, 14, 7, 5, 11,
         10, 15, 4, 2, 7, 12, 9, 5, 6, 1, 13, 14, 0, 11, 3, 8,
         9, 14, 15, 5, 2, 8, 12, 3, 7, 0, 4, 10, 1, 13, 11, 6,
         4, 3, 2, 12, 9, 5, 15, 10, 11, 14, 1, 7, 6, 0, 8, 13],
        [4, 11, 2, 14, 15, 0, 8, 13, 3, 12, 9, 7, 5, 10, 6, 1,
         13, 0, 11, 7, 4, 9, 1, 10, 14, 3, 5, 12, 2, 15, 8, 6,
         1, 4, 11, 13, 12, 3, 7, 14, 10, 15, 6, 8, 0, 5, 9, 2,
         6, 11, 13, 8, 1, 4, 10, 7, 9, 5, 0, 15, 14, 2, 3, 12],
        [13, 2, 8, 4, 6, 15, 11, 1, 10, 9, 3, 14, 5, 0, 12, 7,
         1, 15, 13, 8, 10, 3, 7, 4, 12, 5, 6, 11, 0, 14, 9, 2,
         7, 11, 4, 1, 9, 12, 14, 2, 0, 6, 10, 13, 15, 3, 5, 8,
         2, 1, 14, 7, 4, 10, 8, 13, 15, 12, 9, 0, 3, 5, 6, 11],
    ]

    private static func bitnum(_ a: [UInt8], _ b: Int, _ c: Int) -> UInt32 {
        let index = (b / 32) * 4 + 3 - (b % 32) / 8
        guard index >= 0, index < a.count else { return 0 }
        let bit = (UInt32(a[index]) >> UInt32(7 - b % 8)) & 1
        return bit << UInt32(c)
    }

    private static func bitnumIntr(_ a: UInt32, _ b: Int, _ c: Int) -> UInt32 {
        ((a >> UInt32(31 - b)) & 1) << UInt32(c)
    }

    private static func bitnumIntl(_ a: UInt32, _ b: Int, _ c: Int) -> UInt32 {
        (((a << UInt32(b)) & 0x8000_0000) >> UInt32(c))
    }

    private static func sboxBit(_ a: UInt32) -> Int {
        Int((a & 32) | ((a & 31) >> 1) | ((a & 1) << 4))
    }

    private static func initialPermutation(_ input: [UInt8]) -> (UInt32, UInt32) {
        let ipS0 = [57, 49, 41, 33, 25, 17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3,
                    61, 53, 45, 37, 29, 21, 13, 5, 63, 55, 47, 39, 31, 23, 15, 7]
        let ipS1 = [56, 48, 40, 32, 24, 16, 8, 0, 58, 50, 42, 34, 26, 18, 10, 2,
                    60, 52, 44, 36, 28, 20, 12, 4, 62, 54, 46, 38, 30, 22, 14, 6]
        var s0: UInt32 = 0
        var s1: UInt32 = 0
        for (index, bit) in ipS0.enumerated() { s0 |= bitnum(input, bit, 31 - index) }
        for (index, bit) in ipS1.enumerated() { s1 |= bitnum(input, bit, 31 - index) }
        return (s0, s1)
    }

    private static func inversePermutation(_ s0: UInt32, _ s1: UInt32) -> [UInt8] {
        func byte(_ pairs: [(UInt32, Int, Int)]) -> UInt8 {
            var value: UInt32 = 0
            for (source, bit, shift) in pairs {
                value |= bitnumIntr(source == 0 ? s0 : s1, bit, shift)
            }
            return UInt8(value & 0xFF)
        }
        var data = [UInt8](repeating: 0, count: 8)
        data[3] = byte([(1, 7, 7), (0, 7, 6), (1, 15, 5), (0, 15, 4),
                        (1, 23, 3), (0, 23, 2), (1, 31, 1), (0, 31, 0)])
        data[2] = byte([(1, 6, 7), (0, 6, 6), (1, 14, 5), (0, 14, 4),
                        (1, 22, 3), (0, 22, 2), (1, 30, 1), (0, 30, 0)])
        data[1] = byte([(1, 5, 7), (0, 5, 6), (1, 13, 5), (0, 13, 4),
                        (1, 21, 3), (0, 21, 2), (1, 29, 1), (0, 29, 0)])
        data[0] = byte([(1, 4, 7), (0, 4, 6), (1, 12, 5), (0, 12, 4),
                        (1, 20, 3), (0, 20, 2), (1, 28, 1), (0, 28, 0)])
        data[7] = byte([(1, 3, 7), (0, 3, 6), (1, 11, 5), (0, 11, 4),
                        (1, 19, 3), (0, 19, 2), (1, 27, 1), (0, 27, 0)])
        data[6] = byte([(1, 2, 7), (0, 2, 6), (1, 10, 5), (0, 10, 4),
                        (1, 18, 3), (0, 18, 2), (1, 26, 1), (0, 26, 0)])
        data[5] = byte([(1, 1, 7), (0, 1, 6), (1, 9, 5), (0, 9, 4),
                        (1, 17, 3), (0, 17, 2), (1, 25, 1), (0, 25, 0)])
        data[4] = byte([(1, 0, 7), (0, 0, 6), (1, 8, 5), (0, 8, 4),
                        (1, 16, 3), (0, 16, 2), (1, 24, 1), (0, 24, 0)])
        return data
    }

    private static func f(_ state: UInt32, _ key: [UInt32]) -> UInt32 {
        let t1 = bitnumIntl(state, 31, 0) | ((state & 0xF000_0000) >> 1)
            | bitnumIntl(state, 4, 5) | bitnumIntl(state, 3, 6)
            | ((state & 0x0F00_0000) >> 3) | bitnumIntl(state, 8, 11)
            | bitnumIntl(state, 7, 12) | ((state & 0x00F0_0000) >> 5)
            | bitnumIntl(state, 12, 17) | bitnumIntl(state, 11, 18)
            | ((state & 0x000F_0000) >> 7) | bitnumIntl(state, 16, 23)
        let t2 = bitnumIntl(state, 15, 0) | ((state & 0x0000_F000) << 15)
            | bitnumIntl(state, 20, 5) | bitnumIntl(state, 19, 6)
            | ((state & 0x0000_0F00) << 13) | bitnumIntl(state, 24, 11)
            | bitnumIntl(state, 23, 12) | ((state & 0x0000_00F0) << 11)
            | bitnumIntl(state, 28, 17) | bitnumIntl(state, 27, 18)
            | ((state & 0x0000_000F) << 9) | bitnumIntl(state, 0, 23)

        var expanded: [UInt8] = [
            UInt8((t1 >> 24) & 0xFF), UInt8((t1 >> 16) & 0xFF), UInt8((t1 >> 8) & 0xFF),
            UInt8((t2 >> 24) & 0xFF), UInt8((t2 >> 16) & 0xFF), UInt8((t2 >> 8) & 0xFF),
        ]
        for index in 0..<6 { expanded[index] ^= UInt8(truncatingIfNeeded: key[index]) }

        let substituted: UInt32 = (sbox[0][sboxBit(UInt32(expanded[0]) >> 2)] << 28)
            | (sbox[1][sboxBit(((UInt32(expanded[0]) & 0x03) << 4) | (UInt32(expanded[1]) >> 4))] << 24)
            | (sbox[2][sboxBit(((UInt32(expanded[1]) & 0x0F) << 2) | (UInt32(expanded[2]) >> 6))] << 20)
            | (sbox[3][sboxBit(UInt32(expanded[2]) & 0x3F)] << 16)
            | (sbox[4][sboxBit(UInt32(expanded[3]) >> 2)] << 12)
            | (sbox[5][sboxBit(((UInt32(expanded[3]) & 0x03) << 4) | (UInt32(expanded[4]) >> 4))] << 8)
            | (sbox[6][sboxBit(((UInt32(expanded[4]) & 0x0F) << 2) | (UInt32(expanded[5]) >> 6))] << 4)
            | sbox[7][sboxBit(UInt32(expanded[5]) & 0x3F)]

        return bitnumIntl(substituted, 15, 0) | bitnumIntl(substituted, 6, 1)
            | bitnumIntl(substituted, 19, 2) | bitnumIntl(substituted, 20, 3)
            | bitnumIntl(substituted, 28, 4) | bitnumIntl(substituted, 11, 5)
            | bitnumIntl(substituted, 27, 6) | bitnumIntl(substituted, 16, 7)
            | bitnumIntl(substituted, 0, 8) | bitnumIntl(substituted, 14, 9)
            | bitnumIntl(substituted, 22, 10) | bitnumIntl(substituted, 25, 11)
            | bitnumIntl(substituted, 4, 12) | bitnumIntl(substituted, 17, 13)
            | bitnumIntl(substituted, 30, 14) | bitnumIntl(substituted, 9, 15)
            | bitnumIntl(substituted, 1, 16) | bitnumIntl(substituted, 7, 17)
            | bitnumIntl(substituted, 23, 18) | bitnumIntl(substituted, 13, 19)
            | bitnumIntl(substituted, 31, 20) | bitnumIntl(substituted, 26, 21)
            | bitnumIntl(substituted, 2, 22) | bitnumIntl(substituted, 8, 23)
            | bitnumIntl(substituted, 18, 24) | bitnumIntl(substituted, 12, 25)
            | bitnumIntl(substituted, 29, 26) | bitnumIntl(substituted, 5, 27)
            | bitnumIntl(substituted, 21, 28) | bitnumIntl(substituted, 10, 29)
            | bitnumIntl(substituted, 3, 30) | bitnumIntl(substituted, 24, 31)
    }

    private static func crypt(_ input: [UInt8], _ keys: [[UInt32]]) -> [UInt8] {
        var (s0, s1) = initialPermutation(input)
        for index in 0..<15 {
            let previousS1 = s1
            s1 = f(s1, keys[index]) ^ s0
            s0 = previousS1
        }
        s0 = f(s1, keys[15]) ^ s0
        return inversePermutation(s0, s1)
    }

    private static func keySchedule(_ key: [UInt8], decrypt: Bool) -> [[UInt32]] {
        var schedule = [[UInt32]](repeating: [UInt32](repeating: 0, count: 6), count: 16)
        let shifts = [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1]
        let permC = [56, 48, 40, 32, 24, 16, 8, 0, 57, 49, 41, 33, 25, 17, 9, 1,
                     58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35]
        let permD = [62, 54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5,
                     60, 52, 44, 36, 28, 20, 12, 4, 27, 19, 11, 3]
        let compression = [13, 16, 10, 23, 0, 4, 2, 27, 14, 5, 20, 9, 22, 18, 11, 3,
                           25, 7, 15, 6, 26, 19, 12, 1, 40, 51, 30, 36,
                           46, 54, 29, 39, 50, 44, 32, 47, 43, 48, 38, 55,
                           33, 52, 45, 41, 49, 35, 28, 31]
        var c: UInt32 = 0
        var d: UInt32 = 0
        for index in 0..<28 {
            c |= bitnum(key, permC[index], 31 - index)
            d |= bitnum(key, permD[index], 31 - index)
        }
        for index in 0..<16 {
            let shift = UInt32(shifts[index])
            c = ((c << shift) | (c >> (28 - shift))) & 0xFFFF_FFF0
            d = ((d << shift) | (d >> (28 - shift))) & 0xFFFF_FFF0
            let target = decrypt ? 15 - index : index
            for position in 0..<6 { schedule[target][position] = 0 }
            for position in 0..<24 {
                schedule[target][position / 8] |= bitnumIntr(c, compression[position], 7 - (position % 8))
            }
            for position in 24..<48 {
                schedule[target][position / 8] |= bitnumIntr(d, compression[position] - 27,
                                                            7 - (position % 8))
            }
        }
        return schedule
    }

    static func schedules(key: [UInt8], decrypting: Bool) -> [[[UInt32]]] {
        let k0 = Array(key[0..<8])
        let k1 = Array(key[8..<16])
        let k2 = Array(key[16..<24])
        if decrypting {
            return [keySchedule(k2, decrypt: true), keySchedule(k1, decrypt: false),
                    keySchedule(k0, decrypt: true)]
        }
        return [keySchedule(k0, decrypt: false), keySchedule(k1, decrypt: true),
                keySchedule(k2, decrypt: false)]
    }

    static func crypt(_ block: [UInt8], _ schedules: [[[UInt32]]]) -> [UInt8] {
        var data = block
        for schedule in schedules {
            data = crypt(data, schedule)
        }
        return data
    }
}

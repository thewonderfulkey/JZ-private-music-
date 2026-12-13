import Foundation

public enum Inflate {
    public static func decompress(_ data: Data) throws(AppFailure) -> Data {
        let bytes = [UInt8](data)
        if hasZlibHeader(bytes) {
            do {
                return try inflateDeflate(Array(bytes.dropFirst(2)))
            } catch {
                return try inflateDeflate(bytes)
            }
        }
        return try inflateDeflate(bytes)
    }

    public static func rawDeflate(_ data: Data) throws(AppFailure) -> Data {
        try inflateDeflate([UInt8](data))
    }

    private static func hasZlibHeader(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 2 else { return false }
        let cmf = Int(bytes[0])
        let flg = Int(bytes[1])
        return (cmf & 0x0F) == 8 && ((cmf << 8) | flg) % 31 == 0
    }

    static func inflateDeflate(_ bytes: [UInt8]) throws(AppFailure) -> Data {
        var reader = DeflateBitReader(bytes: bytes)
        var output = Data()
        let maximum = LyricsPolicies.inflateMaximumOutputBytes
        output.reserveCapacity(min(bytes.count * 4, maximum))
        var isFinal = false
        while !isFinal {
            isFinal = try reader.readBit() == 1
            switch try reader.readBits(2) {
            case 0:
                try copyStoredBlock(&reader, into: &output, maximum: maximum)
            case 1:
                try decodeHuffmanBlock(&reader, into: &output,
                                       literal: .fixedLiteral, distance: .fixedDistance,
                                       maximum: maximum)
            case 2:
                try decodeDynamicBlock(&reader, into: &output, maximum: maximum)
            default:
                throw AppFailure.decodeFailed
            }
        }
        return output
    }

    private static func copyStoredBlock(_ reader: inout DeflateBitReader, into output: inout Data,
                                        maximum: Int) throws(AppFailure) {
        reader.alignToByte()
        let length = Int(try reader.readUInt16LE())
        let inverse = Int(try reader.readUInt16LE())
        guard (length ^ 0xFFFF) == inverse else { throw AppFailure.decodeFailed }
        guard output.count + length <= maximum else { throw AppFailure.decodeFailed }
        for _ in 0..<length {
            output.append(try reader.readByte())
        }
    }

    private static func decodeDynamicBlock(_ reader: inout DeflateBitReader, into output: inout Data,
                                           maximum: Int) throws(AppFailure) {
        let literalCount = try reader.readBits(5) + 257
        let distanceCount = try reader.readBits(5) + 1
        let codeLengthCount = try reader.readBits(4) + 4
        var codeLengths = [Int](repeating: 0, count: 19)
        for index in 0..<codeLengthCount {
            codeLengths[codeLengthOrder[index]] = try reader.readBits(3)
        }
        let codeLengthTable = HuffmanTable(lengths: codeLengths)
        let total = literalCount + distanceCount
        var lengths: [Int] = []
        lengths.reserveCapacity(total)
        while lengths.count < total {
            let symbol = try codeLengthTable.decode(&reader)
            switch symbol {
            case 0...15:
                lengths.append(symbol)
            case 16:
                guard let previous = lengths.last else { throw AppFailure.decodeFailed }
                let repeatCount = try reader.readBits(2) + 3
                guard lengths.count + repeatCount <= total else { throw AppFailure.decodeFailed }
                lengths.append(contentsOf: repeatElement(previous, count: repeatCount))
            case 17:
                let repeatCount = try reader.readBits(3) + 3
                guard lengths.count + repeatCount <= total else { throw AppFailure.decodeFailed }
                lengths.append(contentsOf: repeatElement(0, count: repeatCount))
            case 18:
                let repeatCount = try reader.readBits(7) + 11
                guard lengths.count + repeatCount <= total else { throw AppFailure.decodeFailed }
                lengths.append(contentsOf: repeatElement(0, count: repeatCount))
            default:
                throw AppFailure.decodeFailed
            }
        }
        let literal = HuffmanTable(lengths: Array(lengths[0..<literalCount]))
        let distance = HuffmanTable(lengths: Array(lengths[literalCount..<total]))
        try decodeHuffmanBlock(&reader, into: &output,
                               literal: literal, distance: distance, maximum: maximum)
    }

    private static func decodeHuffmanBlock(_ reader: inout DeflateBitReader, into output: inout Data,
                                           literal: HuffmanTable, distance: HuffmanTable,
                                           maximum: Int) throws(AppFailure) {
        while true {
            let symbol = try literal.decode(&reader)
            if symbol < 256 {
                guard output.count < maximum else { throw AppFailure.decodeFailed }
                output.append(UInt8(symbol))
                continue
            }
            if symbol == 256 { return }
            guard symbol >= 257, symbol <= 285 else { throw AppFailure.decodeFailed }
            let lengthIndex = symbol - 257
            let length = lengthBase[lengthIndex] + (try reader.readBits(lengthExtra[lengthIndex]))
            let distanceSymbol = try distance.decode(&reader)
            guard distanceSymbol < distanceBase.count else { throw AppFailure.decodeFailed }
            let back = distanceBase[distanceSymbol] + (try reader.readBits(distanceExtra[distanceSymbol]))
            guard back <= output.count else { throw AppFailure.decodeFailed }
            guard output.count + length <= maximum else { throw AppFailure.decodeFailed }
            for _ in 0..<length {
                output.append(output[output.count - back])
            }
        }
    }

    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    private static let lengthBase = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
    ]

    private static let lengthExtra = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
    ]

    private static let distanceBase = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129,
        193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097,
        6145, 8193, 12289, 16385, 24577,
    ]

    private static let distanceExtra = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6,
        6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
    ]
}

struct DeflateBitReader: Sendable {
    let bytes: [UInt8]
    var byteIndex = 0
    var bitOffset = 0

    mutating func readBit() throws(AppFailure) -> Int {
        guard byteIndex < bytes.count else { throw AppFailure.decodeFailed }
        let bit = (Int(bytes[byteIndex]) >> bitOffset) & 1
        bitOffset += 1
        if bitOffset == 8 {
            bitOffset = 0
            byteIndex += 1
        }
        return bit
    }

    mutating func readBits(_ count: Int) throws(AppFailure) -> Int {
        var value = 0
        for index in 0..<count {
            value |= (try readBit()) << index
        }
        return value
    }

    mutating func alignToByte() {
        if bitOffset != 0 {
            bitOffset = 0
            byteIndex += 1
        }
    }

    mutating func readByte() throws(AppFailure) -> UInt8 {
        guard bitOffset == 0, byteIndex < bytes.count else { throw AppFailure.decodeFailed }
        let byte = bytes[byteIndex]
        byteIndex += 1
        return byte
    }

    mutating func readUInt16LE() throws(AppFailure) -> UInt16 {
        let low = UInt16(try readByte())
        let high = UInt16(try readByte())
        return low | (high << 8)
    }
}

struct HuffmanTable: Sendable {
    private let counts: [Int]
    private let offsets: [Int]
    private let symbols: [Int]
    private let nextCodes: [Int]
    private let maximumBits: Int

    init(lengths: [Int]) {
        let maximumBits = lengths.max() ?? 0
        self.maximumBits = maximumBits
        guard maximumBits > 0 else {
            counts = []
            offsets = []
            symbols = []
            nextCodes = []
            return
        }
        var counts = [Int](repeating: 0, count: maximumBits + 1)
        for length in lengths where length > 0 {
            counts[length] += 1
        }
        var offsets = [Int](repeating: 0, count: maximumBits + 1)
        var running = 0
        for bits in 1...maximumBits {
            offsets[bits] = running
            running += counts[bits]
        }
        var symbols = [Int](repeating: 0, count: running)
        var cursors = offsets
        for (symbol, length) in lengths.enumerated() where length > 0 {
            symbols[cursors[length]] = symbol
            cursors[length] += 1
        }
        var nextCodes = [Int](repeating: 0, count: maximumBits + 1)
        var code = 0
        for bits in 1...maximumBits {
            code = (code + counts[bits - 1]) << 1
            nextCodes[bits] = code
        }
        self.counts = counts
        self.offsets = offsets
        self.symbols = symbols
        self.nextCodes = nextCodes
    }

    func decode(_ reader: inout DeflateBitReader) throws(AppFailure) -> Int {
        guard maximumBits > 0 else { throw AppFailure.decodeFailed }
        var code = 0
        for bits in 1...maximumBits {
            code = (code << 1) | (try reader.readBit())
            let delta = code - nextCodes[bits]
            if delta >= 0, delta < counts[bits] {
                return symbols[offsets[bits] + delta]
            }
        }
        throw AppFailure.decodeFailed
    }

    static let fixedLiteral = HuffmanTable(lengths: fixedLiteralLengths)
    static let fixedDistance = HuffmanTable(lengths: [Int](repeating: 5, count: 32))

    private static let fixedLiteralLengths: [Int] = {
        var lengths = [Int](repeating: 0, count: 288)
        for symbol in 0...143 { lengths[symbol] = 8 }
        for symbol in 144...255 { lengths[symbol] = 9 }
        for symbol in 256...279 { lengths[symbol] = 7 }
        for symbol in 280...287 { lengths[symbol] = 8 }
        return lengths
    }()
}

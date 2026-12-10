import Foundation







enum DownloadGuard {




    static let sizeTolerance: Double = 0.95




    static func isComplete(actual: Int64, expected: Int64) -> Bool {
        guard expected > 0 else { return true }
        return actual > 0 && Double(actual) >= Double(expected) * sizeTolerance
    }


    static func shortfall(actual: Int64, expected: Int64) -> Double {
        guard expected > 0 else { return 0 }
        return max(0, 1 - Double(max(actual, 0)) / Double(expected))
    }


    static func refusalReason(wifiOnly: Bool, onWiFi: Bool) -> String? {
        guard wifiOnly, !onWiFi else { return nil }
        return "已开启「仅 Wi-Fi 下载」，当前不是 Wi-Fi。可在设置里关掉它，或连上 Wi-Fi 再下。"
    }


    static func qualityOptions() -> [QualityLevel] {
        QualityLevel.allCases.sorted { $0.sortOrder > $1.sortOrder }
    }


    static func sizeText(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "待核对" }
        return ByteText.human(bytes)
    }




    struct Verdict: Equatable {
        let container: String
        let kbps: Int64
        let quality: QualityLevel
        let extensionName: String
    }





    static func verdict(prefix: [UInt8], size: Int64, durationSec: Int) -> Verdict {
        let container = StreamVerifier.sniffHead(prefix)
        let facts = StreamVerifier.AudioFacts(container: container, totalBytes: size)
        let (quality, ext) = QualityFacts.of(facts, durationSec: durationSec)
        return Verdict(container: container,
                       kbps: QualityFacts.kbps(size, durationSec),
                       quality: quality,
                       extensionName: ext)
    }


    static func downgradeNote(_ verdict: Verdict, requested: QualityLevel) -> String? {
        guard verdict.quality.sortOrder < requested.sortOrder else { return nil }
        return "实测 \(verdict.container.uppercased()) · \(verdict.kbps) kbps（\(verdict.quality.displayName)），没达到 \(requested.displayName)"
    }
}

import Foundation
import JZDomain

/// 关于页版本号（FR-SET-011）：只从 `Bundle.main` 的 Info.plist 读，不另存第二份版本号。
public struct BundleVersionLive: AppVersionReading {
    private static let missingValue = "—"
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    public func appVersion() async -> AppVersion {
        AppVersion(version: string(for: "CFBundleShortVersionString"),
                   build: string(for: "CFBundleVersion"))
    }

    private func string(for key: String) -> String {
        guard let raw = bundle.object(forInfoDictionaryKey: key) as? String else {
            return Self.missingValue
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.missingValue : trimmed
    }
}

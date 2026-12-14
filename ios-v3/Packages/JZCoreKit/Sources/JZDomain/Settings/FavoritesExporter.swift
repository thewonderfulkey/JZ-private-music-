import Foundation
import JZCore

/// 设置页「导出收藏数据」（FR-SET-010）：
/// 读 `MigrationPaths.newFile(for: .favorites)` 的原始字节，原样写到
/// `ExportPolicies.directory/favorites-<时间戳>.json`；缺源抛 `.fileMissing`，写失败原样上抛。
public struct FavoritesExporter: FavoritesExporting {
    private let files: any FileStore
    private let sourcePath: String?
    private let clock: @Sendable () -> Date

    public init(files: any FileStore,
                sourcePath: String? = nil,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.files = files
        self.sourcePath = sourcePath
        self.clock = clock
    }

    public func exportFavorites() async throws(AppFailure) -> FavoritesExportResult {
        guard let sourcePath = sourcePath ?? MigrationPaths.newFile(for: .favorites) else {
            throw AppFailure.fileMissing
        }
        let data = try await files.read(at: sourcePath)
        let fileName = ExportPolicies.favoritesFileName(at: clock())
        let path = ExportPolicies.directory + "/" + fileName
        try await files.writeAtomically(data, to: path)
        return FavoritesExportResult(fileName: fileName, path: path, bytes: data.count)
    }
}

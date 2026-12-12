import Foundation
import JZCore
import JZDomain

public actor FileStoreLive: FileStore {
    private let baseURL: URL
    private let fileManager: FileManager

    public init(baseURL: URL, fileManager: FileManager = .default) {
        self.baseURL = baseURL
        self.fileManager = fileManager
    }

    public func read(at path: String) async throws(AppFailure) -> Data {
        do {
            return try Data(contentsOf: url(for: path))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            throw AppFailure.fileMissing
        } catch {
            throw AppFailure.unknown("file-read")
        }
    }

    public func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        let target = url(for: path)
        do {
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
        } catch {
            throw AppFailure.unknown("file-write")
        }
    }

    public func remove(at path: String) async throws(AppFailure) {
        do {
            try fileManager.removeItem(at: url(for: path))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            throw AppFailure.fileMissing
        } catch {
            throw AppFailure.unknown("file-remove")
        }
    }

    private func url(for path: String) -> URL {
        baseURL.appendingPathComponent(path)
    }
}

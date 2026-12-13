import Foundation
import JZCore
import JZDomain

/// 下载落盘：Documents/Downloads 下的真实文件（文件 App 可见）。
public struct DownloadFileWriter: DownloadFilePort {
    private let directory: URL
    private let diagnostics: (any DiagnosticsPort)?

    public init(directory: URL, diagnostics: (any DiagnosticsPort)? = nil) {
        self.directory = directory
        self.diagnostics = diagnostics
    }

    public func write(_ data: Data, fileName: String) async throws(AppFailure) -> URL {
        do {
            try FileManager.default.createDirectory(at: directory,
                                                    withIntermediateDirectories: true)
        } catch {
            diagnostics?.record("download-mkdir-failed", level: .error)
            throw AppFailure.unknown("download-mkdir")
        }
        let url = directory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            diagnostics?.record("download-write-failed", level: .error)
            throw AppFailure.unknown("download-write")
        }
        return url
    }

    public func exists(at path: String) async -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    public func remove(at path: String) async {
        do {
            try FileManager.default.removeItem(atPath: path)
        } catch {
            diagnostics?.record("download-remove-failed", level: .warning)
        }
    }
}

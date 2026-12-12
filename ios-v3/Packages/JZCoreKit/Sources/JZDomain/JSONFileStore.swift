import Foundation
import JZCore

public enum StoreOutcome<Payload: Sendable>: Sendable {
    case empty
    case loaded(Payload)
    case recoveredFromBackup(Payload)
    case unrecoverable(AppFailure)
}

public struct Envelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var currentSchema: Int { 1 }

    public let schema: Int
    public let savedAt: Date
    public let payload: Payload

    public init(payload: Payload, schema: Int = Envelope.currentSchema, savedAt: Date = Date()) {
        self.schema = schema
        self.savedAt = savedAt
        self.payload = payload
    }
}

public actor JSONFileStore {
    public static let backupSuffix = ".bak"

    private let files: FileStore
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(files: FileStore) {
        self.files = files
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()
    }

    public static func backupPath(for path: String) -> String {
        path + backupSuffix
    }

    public func save<Payload: Codable & Sendable>(_ payload: Payload, to path: String) async throws(AppFailure) {
        let data: Data
        do {
            data = try encoder.encode(Envelope(payload: payload))
        } catch {
            throw AppFailure.unknown("encode")
        }

        do {
            let existing = try await files.read(at: path)
            try await files.writeAtomically(existing, to: Self.backupPath(for: path))
        } catch let failure {
            if failure != .fileMissing { throw failure }
        }

        try await files.writeAtomically(data, to: path)
    }

    public func load<Payload: Codable & Sendable>(_ type: Payload.Type,
                                                  from path: String) async -> StoreOutcome<Payload> {
        var mainFailure: AppFailure = .fileMissing

        do {
            let data = try await files.read(at: path)
            let result: Result<Payload, AppFailure> = decode(data)
            switch result {
            case .success(let payload):
                return .loaded(payload)
            case .failure(let failure):
                mainFailure = failure
            }
        } catch let failure {
            mainFailure = failure
        }

        do {
            let backup = try await files.read(at: Self.backupPath(for: path))
            let result: Result<Payload, AppFailure> = decode(backup)
            switch result {
            case .success(let payload):
                do {
                    try await files.writeAtomically(backup, to: path)
                } catch {
                    _ = error
                }
                return .recoveredFromBackup(payload)
            case .failure:
                break
            }
        } catch {
            _ = error
        }

        if mainFailure == .fileMissing { return .empty }
        return .unrecoverable(mainFailure)
    }

    private func decode<Payload: Codable & Sendable>(_ data: Data) -> Result<Payload, AppFailure> {
        do {
            let envelope = try decoder.decode(Envelope<Payload>.self, from: data)
            guard envelope.schema <= Envelope<Payload>.currentSchema else {
                return .failure(.unknown("schema-newer"))
            }
            return .success(envelope.payload)
        } catch {
            return .failure(.decodeFailed)
        }
    }
}

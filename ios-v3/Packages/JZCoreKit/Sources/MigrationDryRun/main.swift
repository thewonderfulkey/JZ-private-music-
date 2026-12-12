import Foundation
import JZCore
import JZDomain

private struct Options {
    var root: String
    var listing: String?
    var prefs: String?
    var output: String?
}

private func parseOptions() -> Options {
    var options = Options(root: ".", listing: nil, prefs: nil, output: nil)
    var arguments = Array(CommandLine.arguments.dropFirst())
    while let flag = arguments.first {
        arguments.removeFirst()
        let value = arguments.first ?? ""
        if !arguments.isEmpty { arguments.removeFirst() }
        switch flag {
        case "--root": options.root = value
        case "--listing": options.listing = value
        case "--prefs": options.prefs = value
        case "--out": options.output = value
        default: break
        }
    }
    return options
}

private func loadManifest(_ path: String) -> [String: Int64] {
    guard let data = FileManager.default.contents(atPath: path),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let entries = object["entries"] as? [[String: Any]] else {
        return [:]
    }
    var sizes: [String: Int64] = [:]
    for entry in entries where (entry["kind"] as? String) == "file" {
        guard let remote = entry["remote"] as? String else { continue }
        sizes[remote] = (entry["size"] as? NSNumber)?.int64Value ?? 0
    }
    return sizes
}

private actor ManifestLegacySource: LegacySource {
    private let root: URL
    private let manifest: [String: Int64]

    init(root: URL, manifest: [String: Int64]) {
        self.root = root
        self.manifest = manifest
    }

    func exists(_ path: String) async -> Bool {
        if FileManager.default.fileExists(atPath: url(for: path).path) { return true }
        let prefix = path + "/"
        return manifest.keys.contains { $0 == path || $0.hasPrefix(prefix) }
    }

    func read(_ path: String) async throws(AppFailure) -> Data {
        do {
            return try Data(contentsOf: url(for: path))
        } catch {
            throw AppFailure.fileMissing
        }
    }

    func list(_ path: String) async -> [LegacyFileEntry] {
        let prefix = path + "/"
        var entries: [LegacyFileEntry] = []
        for (remote, size) in manifest where remote.hasPrefix(prefix) {
            let rest = String(remote.dropFirst(prefix.count))
            if !rest.isEmpty, !rest.contains("/") {
                entries.append(LegacyFileEntry(name: rest, size: size))
            }
        }
        if entries.isEmpty {
            let directory = url(for: path)
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
                return []
            }
            for name in names {
                let file = directory.appendingPathComponent(name)
                let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?
                    .int64Value ?? 0
                entries.append(LegacyFileEntry(name: name, size: size))
            }
        }
        return entries.sorted { $0.name < $1.name }
    }

    func size(of path: String) async -> Int64? {
        if let size = manifest[path] { return size }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url(for: path).path) else {
            return nil
        }
        return (attributes[.size] as? NSNumber)?.int64Value
    }

    private func url(for path: String) -> URL {
        root.appendingPathComponent(path)
    }
}

private struct PlistLegacyPreferences: LegacyPreferences {
    let values: [String: SettingValue]

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dictionary = plist as? [String: Any] else {
            return nil
        }
        var mapped: [String: SettingValue] = [:]
        for (key, raw) in dictionary {
            if let value = Self.convert(raw) { mapped[key] = value }
        }
        values = mapped
    }

    func value(forKey key: String) async -> SettingValue? { values[key] }

    private static func convert(_ raw: Any) -> SettingValue? {
        if type(of: raw) == Bool.self, let value = raw as? Bool { return .bool(value) }
        if let value = raw as? Int { return .int(value) }
        if let value = raw as? Double { return .double(value) }
        if let value = raw as? String { return .string(value) }
        if let value = raw as? Data { return .data(value) }
        if let dictionary = raw as? [String: Any] {
            var mapped: [String: Int] = [:]
            for (key, value) in dictionary {
                if let number = value as? Int { mapped[key] = number }
            }
            return .intMap(mapped)
        }
        return nil
    }
}

private struct EmptyFileStore: FileStore {
    func read(at path: String) async throws(AppFailure) -> Data { throw AppFailure.fileMissing }
    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        throw AppFailure.unknown("dry-run-only")
    }
    func remove(at path: String) async throws(AppFailure) { throw AppFailure.fileMissing }
}

private struct EmptyPreferences: LegacyPreferences {
    func value(forKey key: String) async -> SettingValue? { nil }
}

@main
struct MigrationDryRun {
    static func main() async {
        let options = parseOptions()
        let root = URL(fileURLWithPath: options.root, isDirectory: true)
        let manifest = options.listing.map { loadManifest($0) } ?? [:]
        let source = ManifestLegacySource(root: root, manifest: manifest)
        let preferences: LegacyPreferences
        if let path = options.prefs, let parsed = PlistLegacyPreferences(path: path) {
            preferences = parsed
        } else {
            preferences = EmptyPreferences()
        }

        let engine = MigrationEngine(files: EmptyFileStore(), legacy: source, preferences: preferences)
        let report = await engine.dryRun()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(report),
              let text = String(data: data, encoding: .utf8) else {
            FileHandle.standardError.write(Data("report-encode-failed\n".utf8))
            exit(3)
        }
        print(text)
        if let output = options.output {
            try? text.write(toFile: output, atomically: true, encoding: .utf8)
        }
        exit(report.completed ? 0 : 1)
    }
}

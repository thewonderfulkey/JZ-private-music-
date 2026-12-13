import Foundation
import JZCore

/// 下载唯一入口（FR-DL-001）：两段式——先解析选档（`prepare`），用户确认后才落盘（`commit`）。
public actor DownloadEngine: DownloadServing {
    private let streams: any QualityStreamServing
    private let transport: any HTTPTransport
    private let files: any DownloadFilePort
    private let records: JSONFileStore
    private let recordsPath: String
    private let diagnostics: any DiagnosticsPort

    public init(streams: any QualityStreamServing, transport: any HTTPTransport,
                files: any DownloadFilePort, recordsFiles: any FileStore,
                recordsPath: String = DownloadPolicies.recordsPath,
                diagnostics: any DiagnosticsPort) {
        self.streams = streams
        self.transport = transport
        self.files = files
        self.records = JSONFileStore(files: recordsFiles)
        self.recordsPath = recordsPath
        self.diagnostics = diagnostics
    }

    // MARK: - 选档

    public func prepare(_ track: DisplayedTrack,
                        quality: QualityTier) async -> DownloadPreparationResult {
        let target = PlaybackTarget(display: track)
        let deadline = Deadline.after(TimeBudget.firstAudio)
        switch await streams.resolve(target, quality: quality, before: deadline) {
        case .failed(let failure):
            diagnostics.record("download.prepare-failed \(track.id.key) \(failure)", level: .warning)
            return .failed(failure)
        case .resolved(let audio):
            let actual = QualityPicker.tier(for: audio.facts.measuredKbps,
                                            container: audio.facts.container)
            return .ready(DownloadPreparation(track: track, requestedQuality: quality,
                                              actualQuality: actual, backend: audio.backend,
                                              container: audio.facts.container, audio: audio))
        }
    }

    // MARK: - 落盘

    public func commit(_ preparation: DownloadPreparation) async -> DownloadOutcome {
        if preparation.audio.origin.isLocal {
            return await adopt(preparation)
        }
        let request = HTTPRequest(method: .get, url: preparation.audio.url,
                                  headers: preparation.audio.headers)
        let deadline = Deadline.after(DownloadPolicies.fileBudget)
        let response: HTTPResponse
        do {
            response = try await transport.send(request, before: deadline)
        } catch let failure as AppFailure {
            diagnostics.record("download.fetch-failed \(failure)", level: .error)
            return .failed(failure)
        } catch {
            return .failed(.unknown("download-transport"))
        }
        guard response.isSuccess else { return .failed(.httpStatus(response.status)) }

        let body = response.body
        let totalBytes = Int64(body.count)
        guard totalBytes > 0, totalBytes <= DownloadPolicies.maxFileBytes else {
            return .failed(.verifyFailed)
        }
        let head = [UInt8](body.prefix(StreamPolicies.sniffHeadBytes))
        guard !StreamVerifier.looksLikeMarkup(head: head) else { return .failed(.fakeHTTP200) }

        let duration = preparation.track.duration
        let facts = AudioFacts(container: StreamVerifier.sniffContainer(head: head),
                               totalBytes: totalBytes,
                               measuredKbps: StreamVerifier.kbps(totalBytes: totalBytes,
                                                                duration: duration),
                               measuredDuration: duration > 0 ? duration : nil,
                               method: .rangeSniff)
        let candidate = StreamCandidate(url: preparation.audio.url,
                                        backend: preparation.backend,
                                        declaredContainer: preparation.container,
                                        headers: preparation.audio.headers)
        switch StreamVerifier.admit(candidate, facts: facts, expectedDuration: duration) {
        case .rejected(let failure):
            diagnostics.record("download.rejected \(failure)", level: .warning)
            return .failed(failure)
        case .admitted(let admitted):
            return await persist(body, preparation: preparation, facts: admitted)
        }
    }

    public func downloadedFile(for id: TrackID) async -> DownloadedFile? {
        let all = await loadRecords()
        guard let record = all.first(where: { $0.song.id == id && $0.status == Self.completed }),
              let path = record.localPath, await files.exists(at: path) else { return nil }
        return DownloadedFile(trackID: id, url: URL(fileURLWithPath: path),
                              fileName: record.fileName, bytes: record.receivedBytes,
                              quality: QualityTier(rawValue: record.quality) ?? .standard,
                              backend: BackendID(record.backendName),
                              container: AudioContainer(
                                  rawValue: (record.fileName as NSString).pathExtension
                              ) ?? .unknown)
    }

    // MARK: - 内部

    private func adopt(_ preparation: DownloadPreparation) async -> DownloadOutcome {
        let path = preparation.audio.url.path
        let fileName = preparation.audio.url.lastPathComponent
        let saved = DownloadedFile(trackID: preparation.track.id, url: preparation.audio.url,
                                   fileName: fileName, bytes: preparation.audio.facts.totalBytes,
                                   quality: preparation.actualQuality,
                                   backend: preparation.backend,
                                   container: preparation.audio.facts.container)
        await saveRecord(saved, requested: preparation.requestedQuality)
        return .saved(saved)
    }

    private func persist(_ body: Data, preparation: DownloadPreparation,
                         facts: AudioFacts) async -> DownloadOutcome {
        let fileName = Self.fileName(for: preparation.track, container: facts.container)
        let url: URL
        do {
            url = try await files.write(body, fileName: fileName)
        } catch let failure as AppFailure {
            return .failed(failure)
        } catch {
            return .failed(.unknown("download-write"))
        }
        let saved = DownloadedFile(trackID: preparation.track.id, url: url, fileName: fileName,
                                   bytes: facts.totalBytes,
                                   quality: preparation.actualQuality,
                                   backend: preparation.backend,
                                   container: facts.container)
        await saveRecord(saved, requested: preparation.requestedQuality)
        diagnostics.record("download.saved \(preparation.track.id.key) \(facts.measuredKbps)kbps",
                           level: .info)
        return .saved(saved)
    }

    private func saveRecord(_ file: DownloadedFile, requested: QualityTier) async {
        var all = await loadRecords()
        all.removeAll { $0.song.id == file.trackID }
        let record = DownloadRecord(
            id: UUID(),
            song: Self.legacyTrack(file.trackID, fileName: file.fileName),
            streamURL: "",
            backendName: file.backend.rawValue,
            quality: requested.rawValue,
            fileName: file.fileName,
            localPath: file.url.path,
            status: Self.completed,
            progress: 1,
            receivedBytes: file.bytes,
            totalBytes: file.bytes,
            createdAt: Date(),
            finishedAt: Date(),
            errorMessage: nil,
            actualNote: file.quality.displayName
        )
        all.append(record)
        do {
            try await records.save(all, to: recordsPath)
        } catch {
            diagnostics.record("download.record-failed", level: .error)
        }
    }

    private func loadRecords() async -> [DownloadRecord] {
        switch await records.load([DownloadRecord].self, from: recordsPath) {
        case .loaded(let list), .recoveredFromBackup(let list):
            return list
        case .empty:
            return []
        case .unrecoverable(let failure):
            diagnostics.record("download.records-unreadable:\(failure)", level: .warning)
            return []
        }
    }

    private static let completed = "completed"

    private static func legacyTrack(_ id: TrackID, fileName: String) -> Track {
        Track(platform: id.platform, platformID: id.raw, name: fileName, singer: "",
              album: "", duration: 0)
    }

    static func fileName(for track: DisplayedTrack, container: AudioContainer) -> String {
        let raw = "\(track.artistLine)\(DownloadPolicies.fileNameSeparator)\(track.title)"
        let cleaned = String(raw.unicodeScalars.map { scalar -> String in
            DownloadPolicies.forbiddenFileNameCharacters.contains(scalar) ? "_" : String(scalar)
        }.joined())
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = String(trimmed.prefix(DownloadPolicies.fileNameMaxLength))
        let name = base.isEmpty ? track.id.key : base
        return "\(name).\(container.fileExtension)"
    }
}

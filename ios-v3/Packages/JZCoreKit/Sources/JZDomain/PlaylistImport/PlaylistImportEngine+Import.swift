import Foundation
import JZCore

/// `PlaylistImportEngine` 的导入编排：短链展开 → 适配器取数 → 校验/去重/截断 → 原子落盘 → 发布。
/// 仅由 `activeImport` 任务调用（串行由 actor 的 `activeImport` 保证）。
extension PlaylistImportEngine {
    func performImport(_ text: String) async -> Result<PlaylistImportResult, AppFailure> {
        let totalDeadline = Deadline.after(budget)
        emitProgress(PlaylistImportProgress(stage: .resolvingLink))
        guard !Task.isCancelled else { return .failure(.cancelled) }

        let link: PlaylistLink
        switch await resolveLink(from: text, before: totalDeadline) {
        case .success(let resolved):
            link = resolved
        case .failure(let failure):
            return .failure(failure)
        }
        guard !Task.isCancelled else { return .failure(.cancelled) }

        guard let adapter = adapters[link.platform] else {
            return .failure(.unknown(ImportFailureCode.platformUnsupported))
        }
        emitProgress(PlaylistImportProgress(stage: .fetchingMetadata, platform: link.platform))

        let progress: @Sendable (PlaylistImportProgress) async -> Void = { [weak self] next in
            await self?.emitProgress(next)
        }
        let fetched = await adapter.fetch(link, before: totalDeadline, progress: progress)
        guard !Task.isCancelled else { return .failure(.cancelled) }

        switch fetched {
        case .failure(let failure):
            diagnostics?.record("playlist-import-failed:\(link.platform.rawValue):\(failure)", level: .warning)
            return .failure(failure)
        case .success(let draft):
            return await commitImported(draft: draft, link: link)
        }
    }

    func commitImported(draft: PlaylistImportDraft,
                        link: PlaylistLink) async -> Result<PlaylistImportResult, AppFailure> {
        guard draft.platform == link.platform,
              let platform = ImportRules.onlinePlatform(draft.platform.rawValue) else {
            return .failure(.unknown(ImportFailureCode.platformUnsupported))
        }
        let sourceID = draft.sourceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sourceID.isEmpty else { return .failure(.unknown(ImportFailureCode.unavailable)) }

        // 统一校验/去重/截断：先丢掉非法平台行，再按 TrackID 精确去重，最后截到 1000。
        let valid = ImportRules.dedupeTracks(draft.songs.filter {
            ImportRules.onlinePlatform($0.platform) != nil
        })
        let capped = Array(valid.prefix(ImportPolicies.maxSongs))
        guard !capped.isEmpty else { return .failure(.unknown(ImportFailureCode.empty)) }

        let reported = draft.reportedTotal
        let hitLimit = capped.count < valid.count
            || ((reported ?? 0) > ImportPolicies.maxSongs && capped.count >= ImportPolicies.maxSongs)
        let truncated = draft.truncated || hitLimit
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCreator = draft.creator.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawCover = draft.coverURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cover = (rawCover?.isEmpty ?? true) ? nil : rawCover
        let fresh = ImportedPlaylist(
            platform: platform.rawValue,
            sourceID: sourceID,
            name: trimmedName.isEmpty ? PlaylistImportCopy.defaultPlaylistName(platform) : trimmedName,
            creator: trimmedCreator,
            cover: cover,
            songs: capped,
            importedAt: now().timeIntervalSince1970
        )

        emitProgress(PlaylistImportProgress(stage: .saving, platform: platform,
                                             loaded: capped.count, expected: reported))
        guard !Task.isCancelled else { return .failure(.cancelled) }

        let next = ImportRules.replacing(snapshots, with: fresh, id: { $0.id })
        do {
            try await store.save(next, to: path)
        } catch let failure as AppFailure {
            diagnostics?.record("playlist-import-save-failed:\(failure)", level: .error)
            return .failure(failure)
        } catch {
            diagnostics?.record("playlist-import-save-failed", level: .error)
            return .failure(.unknown("playlist-save"))
        }
        snapshots = next
        loaded = true
        loadFailure = nil
        publishSnapshots()
        diagnostics?.record("playlist-imported:\(fresh.id):\(fresh.songs.count)", level: .info)
        return .success(PlaylistImportResult(playlist: fresh, reportedTotal: reported, truncated: truncated))
    }

    // MARK: - 短链展开（一次 GET；白名单 host；finalURL / Location 落地再识别）

    func resolveLink(from text: String, before deadline: Deadline) async
        -> Result<PlaylistLink, AppFailure> {
        if let link = PlaylistLinkRules.detect(text) { return .success(link) }
        guard let short = PlaylistLinkRules.shortLinkURL(from: text) else {
            return .failure(.unknown(ImportFailureCode.linkUnrecognized))
        }
        let stepDeadline = Deadline.after(TimeBudget.playlistLinkResolve).capped(by: deadline)
        do { try stepDeadline.check() } catch { return .failure(.timeout) }
        let request = HTTPRequest(method: .get, url: short,
                                  headers: PlaylistImportHTTP.htmlHeaders(referer: nil))
        let response: HTTPResponse
        do {
            response = try await transport.send(request, before: stepDeadline)
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("playlist-short-link-transport"))
        }
        guard !Task.isCancelled else { return .failure(.cancelled) }
        if let failure = Self.httpFailure(response.status, allowRedirect: true) {
            return .failure(failure)
        }
        let finalURL: URL
        if let landed = response.finalURL {
            finalURL = landed
        } else if let location = response.headers.first(where: { $0.key.lowercased() == "location" })?.value,
                  let resolved = URL(string: location, relativeTo: short)?.absoluteURL {
            finalURL = resolved
        } else {
            return .failure(.unknown(ImportFailureCode.shortLinkUnresolved))
        }
        guard PlaylistLinkRules.isAllowedFinalURL(finalURL),
              let link = PlaylistLinkRules.detect(url: finalURL) else {
            return .failure(.unknown(ImportFailureCode.shortLinkUnresolved))
        }
        return .success(link)
    }

    static func httpFailure(_ status: Int, allowRedirect: Bool = false) -> AppFailure? {
        if ImportPolicies.rateLimitStatuses.contains(status) {
            return .unknown(ImportFailureCode.rateLimited)
        }
        let accepted = allowRedirect
            ? ImportPolicies.redirectStatusRange.contains(status)
            : ImportPolicies.successStatusRange.contains(status)
        return accepted ? nil : .httpStatus(status)
    }
}

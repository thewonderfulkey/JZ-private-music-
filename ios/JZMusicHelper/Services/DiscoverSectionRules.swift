import Foundation







enum SourceResult: Sendable {
    case ok(DiscoverSource, [Song])
    case failed(DiscoverSource)
}

struct SourceState: Sendable, Equatable {
    let source: DiscoverSource
    let count: Int
    let failed: Bool
}

struct SectionData: Sendable, Equatable {
    let items: [Song]
    let sources: [SourceState]


    var isVisible: Bool { !items.isEmpty }


    var failedSources: [DiscoverSource] { sources.filter(\.failed).map(\.source) }
}

enum DiscoverSectionRules {





    static func combine(_ results: [SourceResult]) -> SectionData {
        var groups: [(DiscoverSource, [Song])] = []
        var states: [SourceState] = []
        for result in results {
            switch result {
            case .ok(let source, let songs):
                groups.append((source, songs))
                states.append(SourceState(source: source, count: songs.count, failed: false))
            case .failed(let source):
                states.append(SourceState(source: source, count: 0, failed: true))
            }
        }
        let merged = DiscoverMergeRules.merge(groups)
        return SectionData(items: merged, sources: states)
    }
}

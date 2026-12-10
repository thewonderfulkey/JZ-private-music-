import Foundation
import Observation











@Observable
final class AppRouter {

    enum Tab: String, CaseIterable, Hashable {
        case discover, favorites, recognize, downloads, settings


        var barTitle: String {
            switch self {
            case .discover: return "发现"
            case .favorites: return "收藏"
            case .recognize: return "识曲"
            case .downloads: return "下载"
            case .settings: return "设置"
            }
        }


        var symbol: String {
            switch self {
            case .discover: return "house"
            case .favorites: return "heart"
            case .recognize: return "waveform"
            case .downloads: return "arrow.down.circle"
            case .settings: return "gearshape"
            }
        }


        var filledSymbol: String {
            switch self {
            case .discover: return "house.fill"
            case .favorites: return "heart.fill"
            case .recognize: return "waveform"
            case .downloads: return "arrow.down.circle.fill"
            case .settings: return "gearshape.fill"
            }
        }


        var accessibilityTitle: String {
            switch self {
            case .discover: return "发现"
            case .favorites: return "我的收藏"
            case .recognize: return "识曲"
            case .downloads: return "下载"
            case .settings: return "设置"
            }
        }
    }


    var tab: Tab = .discover

    var pendingSearch: String?


    var pendingSearchScope: SearchScope?






    var searchPageDepth: Int = 0


    var lastArtistJump: ArtistJump?

    struct ArtistJump {
        let keyword: String
        let scope: SearchScope
        let at: Date
    }


    var suppressSearchFocus = false

    var pendingRecognize = false

    var showPlayer = false

    var showSidebar = false

    var pendingSleep = false

    var sleepPageVisible = false
}

















@MainActor
enum RowTap {

    private static var pending: Task<Void, Never>?



    static func afterHighlight(_ work: @escaping @MainActor () -> Void) {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(PressTiming.rowActionDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            work()
        }
    }
}

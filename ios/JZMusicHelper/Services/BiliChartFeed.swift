import Foundation










@MainActor
@Observable
final class BiliChartFeed {

    enum LoadState {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var state: LoadState = .idle

    private(set) var items: [BiliChartItem] = []
    private(set) var period: BiliPeriod?


    var isVisible: Bool { state == .loaded && !items.isEmpty }

    private let rowLimit = 21

    func loadIfNeeded() async {
        guard state == .idle else { return }
        await reload()
    }

    func reload() async {
        state = .loading
        do {
            let periods = try await BiliChartService.shared.periods(.hot)
            guard let latest = periods.first else {
                fail()
                return
            }
            let all = try await BiliChartService.shared.chart(listID: latest.id)
            guard !all.isEmpty else {
                fail()
                return
            }
            items = Array(all.prefix(rowLimit))
            period = latest
            state = .loaded
        } catch {
            fail()
        }
    }

    private func fail() {
        items = []
        period = nil
        state = .failed
    }
}

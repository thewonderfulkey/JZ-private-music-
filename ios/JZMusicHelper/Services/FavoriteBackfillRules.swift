import Foundation

struct FavoriteBackfillState: Codable, Equatable {
    var attempts: [String: Int] = [:]
    var completedAt: Date?
    var lastRunAt: Date?
}

enum FavoriteBackfillRules {

    static let maxAttempts = 3
    static let maxConsecutiveMissing = 5
    static let passBudgetSeconds: TimeInterval = 60

    static func pendingSongs(favorites: [Song],
                             fingerprints: [String: FavoriteFingerprint],
                             attempts: [String: Int]) -> [Song] {
        favorites.filter {
            fingerprints[$0.id] == nil && (attempts[$0.id] ?? 0) < maxAttempts
        }
    }

    static func isComplete(favorites: [Song],
                           fingerprints: [String: FavoriteFingerprint],
                           attempts: [String: Int]) -> Bool {
        pendingSongs(favorites: favorites, fingerprints: fingerprints, attempts: attempts).isEmpty
    }

    static func recordFailure(_ attempts: [String: Int], songID: String) -> [String: Int] {
        var next = attempts
        next[songID] = min(maxAttempts, (attempts[songID] ?? 0) + 1)
        return next
    }

    static func passExpired(startedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(startedAt) >= passBudgetSeconds
    }

    static func shouldStop(consecutiveMissing: Int) -> Bool {
        consecutiveMissing >= maxConsecutiveMissing
    }
}

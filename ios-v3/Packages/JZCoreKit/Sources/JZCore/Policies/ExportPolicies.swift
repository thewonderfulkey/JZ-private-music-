import Foundation

public enum ExportPolicies {
    public static let directory = "诊断"
    public static let favoritesPrefix = "favorites-"
    public static let fileExtension = "json"

    public static func favoritesFileName(at date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        return favoritesPrefix + stamp + "." + fileExtension
    }
}

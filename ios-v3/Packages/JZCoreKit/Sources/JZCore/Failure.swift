public enum PermissionKind: String, Sendable, Codable, Equatable {
    case microphone
    case files
}

public enum AppFailure: Error, Equatable, Sendable {
    case offline
    case timeout
    case cancelled
    case noSource
    case identityRejected
    case decodeFailed
    case placeholderRejected
    case encryptedRejected
    case fakeHTTP200
    case permissionDenied(PermissionKind)
    case diskFull
    case fileMissing
    case verifyFailed
    case interrupted
    case cellularBlocked
    case platformUnavailable(MusicPlatform)
    case httpStatus(Int)
    case unknown(String)
}

import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private struct StubTransport: HTTPTransport {
    let response: HTTPResponse

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        try deadline.check()
        return response
    }
}

private actor MemoryFileStore: FileStore {
    private var files: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        files[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        files[path] = nil
    }
}

final class PortsTests: XCTestCase {
    func testHTTPResponseSuccessRange() {
        XCTAssertTrue(HTTPResponse(status: 200, body: Data()).isSuccess)
        XCTAssertTrue(HTTPResponse(status: 299, body: Data()).isSuccess)
        XCTAssertFalse(HTTPResponse(status: 300, body: Data()).isSuccess)
        XCTAssertFalse(HTTPResponse(status: 199, body: Data()).isSuccess)
    }

    func testTransportReceivesDeadlineAndReturnsResponse() async throws {
        let transport = StubTransport(response: HTTPResponse(status: 200, body: Data("ok".utf8)))
        let request = HTTPRequest(method: .get, url: URL(string: "https://example.invalid/probe")!)
        let response = try await transport.send(request, before: Deadline.after(.seconds(1)))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.body, Data("ok".utf8))
    }

    func testFileStoreRoundTripAndMissingFileFailure() async throws {
        let store = MemoryFileStore()
        let path = "Data/example.json"
        do {
            _ = try await store.read(at: path)
            XCTFail("没有写过的文件必须报 fileMissing")
        } catch {
            XCTAssertEqual(error as? AppFailure, .fileMissing)
        }
        try await store.writeAtomically(Data("payload".utf8), to: path)
        let readBack = try await store.read(at: path)
        XCTAssertEqual(readBack, Data("payload".utf8))
        try await store.remove(at: path)
        do {
            _ = try await store.read(at: path)
            XCTFail("删除后必须报 fileMissing")
        } catch {
            XCTAssertEqual(error as? AppFailure, .fileMissing)
        }
    }

    func testDiagnosticLevelRawValues() {
        XCTAssertEqual(DiagnosticLevel.allCases.map(\.rawValue), ["info", "warning", "error"])
    }
}

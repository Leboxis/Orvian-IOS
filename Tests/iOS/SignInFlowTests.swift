import XCTest
@testable import Orvian

private final class SignInStubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, Data)
    private static let lock = NSLock()
    private static var handler: Handler?

    static func setHandler(_ newHandler: Handler?) {
        lock.lock()
        handler = newHandler
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.handler
        Self.lock.unlock()

        guard let handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (status, data) = try handler(request)
            let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@MainActor
final class SignInFlowTests: XCTestCase {
    private func makeSession() -> SessionStore {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SignInStubURLProtocol.self]
        let urlSession = URLSession(configuration: config)
        let api = APIClient(session: urlSession)
        return SessionStore(service: KDriveService(api: api))
    }

    private func cleanDefaults() {
        UserDefaults.standard.removeObject(forKey: "orvian.account-id")
        UserDefaults.standard.removeObject(forKey: "orvian.drive-id")
        TokenStore.clear()
    }

    func testFailedSignInKeepsSignedOutPhaseAndSurfacesAPIError() async {
        cleanDefaults()
        defer {
            SignInStubURLProtocol.setHandler(nil)
            cleanDefaults()
        }
        var paths: [String] = []
        let lock = NSLock()
        SignInStubURLProtocol.setHandler { request in
            let path = request.url?.path ?? ""
            lock.lock()
            paths.append(path)
            lock.unlock()
            let body = Data(#"{"result":"error","error":{"code":"not_authorized","description":"Bad token"}}"#.utf8)
            return (401, body)
        }

        let session = makeSession()
        await session.bootstrap()
        XCTAssertEqual(session.phase, .signedOut)

        var observedBootstrapping = false
        let phaseObserver = Task { @MainActor in
            while !Task.isCancelled {
                if session.phase == .bootstrapping {
                    observedBootstrapping = true
                }
                await Task.yield()
            }
        }
        defer { phaseObserver.cancel() }

        do {
            try await session.signIn(token: "invalid-test-token-1234567890")
            XCTFail("Expected signIn to fail on 401")
        } catch let error as APIError {
            XCTAssertTrue(error.isUnauthorized)
        } catch {
            XCTFail("Expected APIError, got \(error)")
        }

        // Laisser l'éventuelle notification .apiUnauthorized se drainer.
        await Task.yield()
        phaseObserver.cancel()

        XCTAssertFalse(observedBootstrapping, "signIn must keep TokenSetupView mounted instead of switching to BootSplash")
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertNil(TokenStore.current())
        XCTAssertEqual(paths, ["/1/account"], "401 must abort immediately without fallback calls")
    }

    func testSuccessfulSignInCallsSingularAccountEndpointAndTransitionsToSignedIn() async throws {
        cleanDefaults()
        defer {
            SignInStubURLProtocol.setHandler(nil)
            cleanDefaults()
        }

        let token = "valid-test-token-1234567890"
        var paths: [String] = []
        let lock = NSLock()
        SignInStubURLProtocol.setHandler { request in
            let path = request.url?.path ?? ""
            lock.lock()
            paths.append(path)
            lock.unlock()
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)")
            if path == "/1/account" {
                return (200, Data(#"{"result":"success","data":[{"id":10,"name":"Perso"}]}"#.utf8))
            }
            if path == "/2/drive" {
                return (200, Data(#"{"result":"success","data":[{"id":55,"name":"Mon Drive","size":1000,"used_size":100,"account_id":10}]}"#.utf8))
            }
            return (404, Data(#"{"result":"error","error":{"code":"object_not_found","description":"Unknown"}}"#.utf8))
        }

        let session = makeSession()
        await session.bootstrap()
        XCTAssertEqual(session.phase, .signedOut)

        try await session.signIn(token: "  \(token)\n")
        XCTAssertEqual(session.phase, .signedIn)
        XCTAssertEqual(session.selectedDrive?.id, 55)
        XCTAssertEqual(session.mainShell?.driveId, 55)
        XCTAssertEqual(paths, ["/1/account", "/2/drive"])
    }

    func testSignInFallsBackToPluralAccountsWhenSingularAccountIsEmpty() async throws {
        cleanDefaults()
        defer {
            SignInStubURLProtocol.setHandler(nil)
            cleanDefaults()
        }

        var paths: [String] = []
        let lock = NSLock()
        SignInStubURLProtocol.setHandler { request in
            let path = request.url?.path ?? ""
            lock.lock()
            paths.append(path)
            lock.unlock()
            if path == "/1/account" {
                return (200, Data(#"{"result":"success","data":[]}"#.utf8))
            }
            if path == "/1/accounts" {
                return (200, Data(#"{"result":"success","data":[{"id":22,"name":"Pro"}]}"#.utf8))
            }
            if path == "/2/drive" {
                return (200, Data(#"{"result":"success","data":[{"id":77,"name":"Drive Pro","size":2000,"used_size":200,"account_id":22}]}"#.utf8))
            }
            return (404, Data(#"{"result":"error","error":{"code":"object_not_found","description":"Unknown"}}"#.utf8))
        }

        let session = makeSession()
        await session.bootstrap()
        try await session.signIn(token: "valid-test-token-1234567890")
        XCTAssertEqual(session.phase, .signedIn)
        XCTAssertEqual(session.selectedDrive?.id, 77)
        XCTAssertEqual(paths, ["/1/account", "/1/accounts", "/2/drive"])
    }

    func testSignInFallsBackToDirectDrivesWhenAccountsEndpointsAreEmpty() async throws {
        cleanDefaults()
        defer {
            SignInStubURLProtocol.setHandler(nil)
            cleanDefaults()
        }

        var queries: [String] = []
        let lock = NSLock()
        SignInStubURLProtocol.setHandler { request in
            let path = request.url?.path ?? ""
            let query = request.url?.query ?? ""
            lock.lock()
            queries.append("\(path)?\(query)")
            lock.unlock()
            if path == "/1/account" || path == "/1/accounts" {
                return (200, Data(#"{"result":"success","data":[]}"#.utf8))
            }
            if path == "/2/drive" {
                return (200, Data(#"{"result":"success","data":[{"id":88,"name":"Direct Drive","size":5000,"used_size":50,"account_id":null}]}"#.utf8))
            }
            return (404, Data(#"{"result":"error","error":{"code":"object_not_found","description":"Unknown"}}"#.utf8))
        }

        let session = makeSession()
        await session.bootstrap()
        try await session.signIn(token: "valid-test-token-1234567890")
        XCTAssertEqual(session.phase, .signedIn)
        XCTAssertEqual(session.selectedDrive?.id, 88)
        XCTAssertEqual(queries, ["/1/account?", "/1/accounts?", "/2/drive?per_page=100"])
    }
}

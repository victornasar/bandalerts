import Foundation
@testable import BandalertsCore

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
        return try Data(contentsOf: url)
    }
    static func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try StripeJSON.decoder().decode(T.self, from: data(name))
    }
}

/// Records every request and answers from fixtures, keyed by path (and cursor).
final class FakeStripe: @unchecked Sendable {
    typealias Route = (URLRequest) throws -> HTTPResponse
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let route: Route

    init(route: @escaping Route) { self.route = route }

    var requests: [URLRequest] { lock.withLock { _requests } }

    var transport: HTTPTransport {
        { [self] request in
            lock.withLock { _requests.append(request) }
            return try route(request)
        }
    }

    static func ok(_ fixture: String) throws -> HTTPResponse {
        HTTPResponse(status: 200, body: try Fixture.data(fixture))
    }

    /// A USD account: two pages of today's transactions, a USD balance, the subscriptions fixture.
    static func usdAccount() -> FakeStripe {
        FakeStripe { req in
            let comps = URLComponents(url: req.url!, resolvingAgainstBaseURL: false)!
            let q = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            switch comps.path {
            case "/v1/balance_transactions":
                return try ok(q["starting_after"] == "txn_003" ? "balance_transactions_usd_page2" : "balance_transactions_usd_page1")
            case "/v1/balance": return try ok("balance_usd")
            case "/v1/subscriptions": return try ok("subscriptions")
            default: return HTTPResponse(status: 404, body: Data())
            }
        }
    }

    static func eurAccount() -> FakeStripe {
        FakeStripe { req in
            switch req.url!.path {
            case "/v1/balance_transactions": return try ok("balance_transactions_eur")
            case "/v1/balance": return try ok("balance_eur")
            case "/v1/subscriptions": return HTTPResponse(status: 200, body: Data(#"{"object":"list","has_more":false,"data":[]}"#.utf8))
            default: return HTTPResponse(status: 404, body: Data())
            }
        }
    }

    static func failing(status: Int = 500) -> FakeStripe {
        FakeStripe { _ in HTTPResponse(status: status, body: Data(#"{"error":{"message":"boom"}}"#.utf8)) }
    }
}

enum LA {
    /// 2026-11-26 00:00:00 PST
    static let nov26Start = 1795680000
    static let nov26Noon = Date(timeIntervalSince1970: 1795723200)
    static let nov27Noon = Date(timeIntervalSince1970: 1795723200 + 86400)
}

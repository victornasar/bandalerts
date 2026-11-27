import Foundation

public struct HTTPResponse: Sendable {
    public let status: Int
    public let body: Data
    public init(status: Int, body: Data) { self.status = status; self.body = body }
}

/// Swappable network layer so tests run against fixture JSON instead of live keys.
public typealias HTTPTransport = @Sendable (URLRequest) async throws -> HTTPResponse

public enum StripeError: Error, Equatable, LocalizedError {
    case http(status: Int, message: String?)
    case decoding(String)
    case transport(String)
    case tooManyPages(limit: Int)
    /// The request was cancelled by us (e.g. the Mac went to sleep). Not a Stripe failure.
    case cancelled

    public var errorDescription: String? {
        switch self {
        case let .http(status, message):
            let base = message ?? HTTPURLResponse.localizedString(forStatusCode: status)
            return Redact.secrets(in: "Stripe \(status): \(base)")
        case let .decoding(detail): return "Unexpected Stripe response (\(detail))"
        case let .transport(detail): return Redact.secrets(in: detail)
        case let .tooManyPages(limit): return "More than \(limit) pages; stopped instead of showing a partial number"
        case .cancelled: return "Cancelled"
        }
    }
}

public struct StripeClient: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public static let apiVersion = "2024-06-20"
    public static let pageSize = 100

    private let apiKey: String
    private let transport: HTTPTransport
    private let baseURL: URL

    public init(apiKey: String,
                transport: @escaping HTTPTransport = StripeClient.urlSessionTransport,
                baseURL: URL = URL(string: "https://api.stripe.com")!) {
        self.apiKey = apiKey
        self.transport = transport
        self.baseURL = baseURL
    }

    // Never expose the key through string conversion or reflection.
    public var description: String { "StripeClient(key: ••••)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }

    // MARK: Endpoints

    /// Every balance transaction created inside `window`, all pages.
    public func balanceTransactions(in window: DayWindow) async throws -> [BalanceTransaction] {
        try await listAll("/v1/balance_transactions", query: [
            URLQueryItem(name: "created[gte]", value: String(window.startUnix)),
            URLQueryItem(name: "created[lt]", value: String(window.endUnix)),
        ])
    }

    public func activeSubscriptions() async throws -> [Subscription] {
        try await listAll("/v1/subscriptions", query: [URLQueryItem(name: "status", value: "active")])
    }

    /// The most recent charges since `since` (one page, newest first), with the customer and
    /// invoice expanded so a sale card can show who bought what. Needs read access to Charges,
    /// Customers and Invoices.
    public func recentCharges(since: Date) async throws -> StripeList<Charge> {
        try await get("/v1/charges", query: [
            URLQueryItem(name: "created[gte]", value: String(Int(since.timeIntervalSince1970))),
            URLQueryItem(name: "limit", value: String(Self.pageSize)),
            URLQueryItem(name: "expand[]", value: "data.customer"),
            URLQueryItem(name: "expand[]", value: "data.invoice"),
        ])
    }

    /// Needs read access to Products.
    public func product(id: String) async throws -> Product {
        try await get("/v1/products/\(id)", query: [])
    }

    public func balance() async throws -> Balance {
        try await get("/v1/balance", query: [])
    }

    /// Confirms the key can read everything the app needs. Throws Stripe's own message
    /// (which names the missing permission) on failure.
    public func checkAccess() async throws {
        let _: StripeList<BalanceTransaction> = try await get("/v1/balance_transactions", query: [URLQueryItem(name: "limit", value: "1")])
        let _: StripeList<Subscription> = try await get("/v1/subscriptions", query: [URLQueryItem(name: "limit", value: "1")])
        _ = try await balance()
    }

    // MARK: Plumbing

    /// Follows `has_more` / `starting_after` until the list is exhausted.
    public func listAll<T: StripeObject>(_ path: String, query: [URLQueryItem], maxPages: Int = 200) async throws -> [T] {
        var all: [T] = []
        var cursor: String?
        for _ in 0..<maxPages {
            var q = query + [URLQueryItem(name: "limit", value: String(Self.pageSize))]
            if let cursor { q.append(URLQueryItem(name: "starting_after", value: cursor)) }
            let page: StripeList<T> = try await get(path, query: q)
            all += page.data
            guard page.hasMore, let last = page.data.last else { return all }
            cursor = last.id
        }
        throw StripeError.tooManyPages(limit: maxPages)
    }

    func get<T: Decodable>(_ path: String, query: [URLQueryItem]) async throws -> T {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "Stripe-Version")
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 20

        let response: HTTPResponse
        do {
            response = try await transport(request)
        } catch let error as StripeError {
            throw error
        } catch is CancellationError {
            throw StripeError.cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw StripeError.cancelled
        } catch {
            throw StripeError.transport(error.localizedDescription)
        }

        guard (200..<300).contains(response.status) else {
            let message = (try? StripeJSON.decoder().decode(StripeErrorEnvelope.self, from: response.body))?.error.message
            throw StripeError.http(status: response.status, message: message)
        }
        do {
            return try StripeJSON.decoder().decode(T.self, from: response.body)
        } catch {
            throw StripeError.decoding(String(describing: error).prefix(200).description)
        }
    }

    /// Ephemeral session: no disk cache, no cookies.
    public static let urlSessionTransport: HTTPTransport = { request in
        let (data, response) = try await sharedSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StripeError.transport("Not an HTTP response")
        }
        return HTTPResponse(status: http.statusCode, body: data)
    }

    private static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpCookieStorage = nil
        return URLSession(configuration: config)
    }()
}

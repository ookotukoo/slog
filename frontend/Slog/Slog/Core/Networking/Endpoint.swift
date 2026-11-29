import Foundation

nonisolated enum RequestBody: Sendable {
    case json(any Encodable & Sendable)
    /// `application/x-www-form-urlencoded` — нужен только для `POST /signin/`.
    case form([URLQueryItem])
}

nonisolated protocol Endpoint: Sendable {
    associatedtype Response: Decodable & Sendable

    var method: HTTPMethod { get }
    /// Путь строго как в контракте, включая завершающий `/` — иначе FastAPI отвечает 307.
    var path: String { get }
    var query: [URLQueryItem] { get }
    var body: RequestBody? { get }
    var requiresAuth: Bool { get }
}

nonisolated extension Endpoint {
    var query: [URLQueryItem] { [] }
    var body: RequestBody? { nil }
    var requiresAuth: Bool { true }
}

nonisolated struct Request<Response: Decodable & Sendable>: Endpoint {
    let method: HTTPMethod
    let path: String
    let query: [URLQueryItem]
    let body: RequestBody?
    let requiresAuth: Bool

    init(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: RequestBody? = nil,
        requiresAuth: Bool = true
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.requiresAuth = requiresAuth
    }
}

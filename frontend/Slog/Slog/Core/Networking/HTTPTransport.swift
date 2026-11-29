import Foundation
import os

/// Сборка запроса, отправка и маппинг ответа в `AppError`. Без состояния и без логики refresh —
/// ей пользуются `APIClient` и `AuthRefresher`, чтобы весь HTTP шёл через один код.
nonisolated struct HTTPTransport: Sendable {
    let baseURL: URL
    let session: URLSession

    func send<E: Endpoint>(_ endpoint: E, accessToken: String?) async throws -> E.Response {
        let request = try makeRequest(endpoint, accessToken: accessToken)
        let (data, response) = try await perform(request)
        return try decode(E.Response.self, from: data, response: response, request: request)
    }

    func makeRequest<E: Endpoint>(_ endpoint: E, accessToken: String?) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw AppError.unknown
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + endpoint.path
        if !endpoint.query.isEmpty {
            components.queryItems = endpoint.query
        }
        guard let url = components.url else { throw AppError.unknown }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }

        switch endpoint.body {
        case .none:
            break
        case .json(let value):
            do {
                request.httpBody = try JSONCoding.makeEncoder().encode(value)
            } catch {
                Logger.network.error("Encoding failed for \(endpoint.path, privacy: .public): \(error)")
                throw AppError.unknown
            }
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        case .form(let items):
            request.httpBody = Data(Self.formEncoded(items).utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    static func formEncoded(_ items: [URLQueryItem]) -> String {
        // RFC 3986 unreserved — остальное (включая `@`, `+`, `&`, `=`) кодируем, иначе пароль исказится.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return items.map { item in
            let name = item.name.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            let value = (item.value ?? "").addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return "\(name)=\(value)"
        }
        .joined(separator: "&")
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let method = request.httpMethod ?? ""
        let path = request.url?.path() ?? ""
        Logger.network.debug("→ \(method, privacy: .public) \(path, privacy: .public)")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Logger.network.error("✗ \(method, privacy: .public) \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw AppError.network
        }
        guard let http = response as? HTTPURLResponse else { throw AppError.unknown }
        Logger.network.debug("← \(http.statusCode) \(method, privacy: .public) \(path, privacy: .public)")
        return (data, http)
    }

    private func decode<T: Decodable>(
        _ type: T.Type,
        from data: Data,
        response: HTTPURLResponse,
        request: URLRequest
    ) throws -> T {
        guard (200..<300).contains(response.statusCode) else {
            throw Self.mapError(statusCode: response.statusCode, data: data)
        }
        do {
            return try JSONCoding.makeDecoder().decode(T.self, from: data)
        } catch {
            let path = request.url?.path() ?? ""
            Logger.network.error("Decoding \(String(describing: T.self), privacy: .public) from \(path, privacy: .public) failed: \(error)")
            throw AppError.decoding
        }
    }

    static func mapError(statusCode: Int, data: Data) -> AppError {
        // 500 приходит plain text `Internal Server Error` — тогда сообщения нет, берём дефолт.
        let message = (try? JSONCoding.makeDecoder().decode(APIErrorResponse.self, from: data))?.message ?? ""
        switch statusCode {
        case 401:
            return .unauthorized
        case 404:
            return .notFound(message)
        case 422:
            return .validation(message)
        case 400, 403, 409:
            return .server(message)
        case 500..<600:
            return .server(message)
        default:
            return .unknown
        }
    }
}

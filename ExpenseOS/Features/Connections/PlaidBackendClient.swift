import Foundation
import ExpenseOSCore

struct PlaidBackendClient {
    let configuration: BackendRuntimeConfiguration
    private let session: URLSession

    init(configuration: BackendRuntimeConfiguration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    func createLinkToken() async throws -> PlaidLinkTokenResponse {
        try await sendRequest(
            pathComponents: ["v1", "plaid", "link-token"],
            body: PlaidLinkTokenRequest(userID: configuration.userID),
            responseType: PlaidLinkTokenResponse.self
        )
    }

    func exchangePublicToken(_ publicToken: String) async throws -> PlaidPublicTokenExchangeResponse {
        try await sendRequest(
            pathComponents: ["v1", "plaid", "public-token", "exchange"],
            body: PlaidPublicTokenExchangeRequest(
                userID: configuration.userID,
                publicToken: publicToken
            ),
            responseType: PlaidPublicTokenExchangeResponse.self
        )
    }

    private func sendRequest<Response: Decodable, RequestBody: Encodable>(
        pathComponents: [String],
        body: RequestBody,
        responseType: Response.Type
    ) async throws -> Response {
        let endpoint = pathComponents.reduce(configuration.baseURL) { partialURL, component in
            partialURL.appendingPathComponent(component)
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let backendMessage = String(data: data, encoding: .utf8) ?? "Unknown backend error"
            throw PlaidBackendClientError.httpFailure(statusCode: httpResponse.statusCode, message: backendMessage)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(responseType, from: data)
    }
}

private struct PlaidLinkTokenRequest: Encodable {
    let userID: String

    enum CodingKeys: String, CodingKey {
        case userID = "userId"
    }
}

struct PlaidLinkTokenResponse: Decodable {
    let provider: String
    let mode: String
    let linkToken: String
    let expiration: Date
    let redirectURI: String?

    enum CodingKeys: String, CodingKey {
        case provider
        case mode
        case linkToken
        case expiration
        case redirectURI = "redirectUri"
    }
}

private struct PlaidPublicTokenExchangeRequest: Encodable {
    let userID: String
    let publicToken: String

    enum CodingKeys: String, CodingKey {
        case userID = "userId"
        case publicToken
    }
}

struct PlaidPublicTokenExchangeResponse: Decodable {
    let provider: String
    let mode: String
    let itemID: String
    let institutionID: String
    let institutionName: String?
    let linkedAt: Date?

    enum CodingKeys: String, CodingKey {
        case provider
        case mode
        case itemID = "itemId"
        case institutionID = "institutionId"
        case institutionName
        case linkedAt
    }
}

enum PlaidBackendClientError: LocalizedError {
    case httpFailure(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case let .httpFailure(statusCode, message):
            "Backend request failed (\(statusCode)): \(message)"
        }
    }
}

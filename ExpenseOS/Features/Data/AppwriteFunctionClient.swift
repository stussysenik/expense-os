import Foundation

/// Invokes an Appwrite Cloud Function as the signed-in user.
///
/// Posts to the executions REST endpoint with the session secret so Appwrite
/// authenticates the caller and injects `x-appwrite-user-id` into the function —
/// the same path the Appwrite SDK's `createExecution` takes internally. It is kept
/// as a `Sendable` value type (not the SDK's non-`Sendable` `Client`) so that
/// `DebtSummaryServicing` conformers stay `Sendable` and the call is unit-testable
/// without the SDK.
struct AppwriteFunctionClient: Sendable {
    let endpoint: URL
    let projectID: String
    let sessionSecret: String
    var urlSession: URLSession = .shared

    /// Executes `functionID` synchronously and returns the bytes the function
    /// wrote to its response body.
    func execute(functionID: String, body: [String: String]? = nil) async throws -> Data {
        let executionsURL = endpoint
            .appendingPathComponent("functions")
            .appendingPathComponent(functionID)
            .appendingPathComponent("executions")

        var request = URLRequest(url: executionsURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(projectID, forHTTPHeaderField: "X-Appwrite-Project")
        request.setValue(sessionSecret, forHTTPHeaderField: "X-Appwrite-Session")

        var payload: [String: Any] = ["async": false]
        if let body {
            let encoded = try JSONEncoder().encode(body)
            payload["body"] = String(decoding: encoded, as: UTF8.self)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let execution = try JSONDecoder().decode(ExecutionEnvelope.self, from: data)
        guard (200...299).contains(execution.responseStatusCode) else {
            throw AppwriteFunctionError.functionFailed(
                status: execution.responseStatusCode,
                message: execution.errors
            )
        }
        return Data(execution.responseBody.utf8)
    }

    private struct ExecutionEnvelope: Decodable {
        let responseStatusCode: Int
        let responseBody: String
        let errors: String
    }
}

enum AppwriteFunctionError: Error, Equatable {
    case functionFailed(status: Int, message: String)
}

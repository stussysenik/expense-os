import ConvexMobile
import Foundation
import LinkKit
import Observation
import UIKit

/// Drives Plaid Link against the Convex backend (build-secure-finance-hub Phase 4.5).
///
/// Replaces the Fastify `PlaidBackendClient` round-trips with two authenticated
/// Convex actions: `plaid:createLinkToken` (before opening Link) and
/// `plaid:exchangePublicToken` (on success). The exchange action persists the
/// envelope-encrypted item and refreshes balances server-side, so the dashboard's
/// reactive `dashboard:snapshot` subscription updates on its own — there is no
/// manual refresh to trigger here.
@MainActor
@Observable
final class ConvexPlaidLinkController {
    // ConvexClient isn't Sendable upstream; mirrors ConvexAuthModel's contract.
    nonisolated(unsafe) private let client: ConvexClient
    private let token: String
    private var handler: Handler?

    var errorMessage: String?
    var isLinking = false

    init(client: ConvexClient, token: String) {
        self.client = client
        self.token = token
    }

    func startLink() async {
        guard !isLinking else { return }

        isLinking = true
        errorMessage = nil

        do {
            let linkToken: LinkTokenResult = try await client.action(
                "plaid:createLinkToken",
                with: ["token": token]
            )
            DiagnosticsCenter.shared.reportPlaid(mode: linkToken.mode)

            var linkConfiguration = LinkTokenConfiguration(
                token: linkToken.linkToken,
                onSuccess: { [weak self] success in
                    Task { await self?.handleSuccess(success) }
                }
            )
            linkConfiguration.noLoadingState = true
            linkConfiguration.showGradientBackground = false
            linkConfiguration.onExit = { [weak self] exit in
                Task { @MainActor in
                    self?.handleExit(exit)
                }
            }

            switch Plaid.create(linkConfiguration) {
            case let .failure(error):
                isLinking = false
                errorMessage = error.localizedDescription

            case let .success(handler):
                self.handler = handler

                guard let presenter = PlaidPresentationContext.topViewController() else {
                    self.handler = nil
                    isLinking = false
                    errorMessage = "ExpenseOS could not find a screen to present Plaid Link."
                    return
                }

                handler.open(presentUsing: .viewController(presenter))
            }
        } catch {
            isLinking = false
            errorMessage = error.localizedDescription
            DiagnosticsCenter.shared.reportLinkError(error.localizedDescription)
        }
    }

    func clearError() {
        errorMessage = nil
    }

    private func handleSuccess(_ success: LinkSuccess) async {
        do {
            let _: ExchangeResult = try await client.action(
                "plaid:exchangePublicToken",
                with: ["token": token, "publicToken": success.publicToken]
            )
            handler = nil
            isLinking = false
        } catch {
            handler = nil
            isLinking = false
            errorMessage = error.localizedDescription
        }
    }

    private func handleExit(_ exit: LinkExit) {
        handler = nil
        isLinking = false

        if let error = exit.error {
            errorMessage = error.localizedDescription
        }
    }

    private struct LinkTokenResult: Decodable {
        let linkToken: String
        let mode: String?
    }

    private struct ExchangeResult: Decodable {
        let itemId: String
    }
}

/// Drives **Plaid Layer** for phone-number login — the sign-in path, not account
/// linking. Unlike `ConvexPlaidLinkController` it holds no session token: it mints
/// a Layer session (`plaid:createLayerSession`), opens Link, and on the
/// `.layerReady` event submits the user's phone number so Plaid can recognize a
/// returning user and run its own OTP. On success it hands the `publicToken` back
/// via `onPublicToken`, where `ConvexAuthModel` exchanges it for a session.
@MainActor
@Observable
final class ConvexLayerLinkController {
    nonisolated(unsafe) private let client: ConvexClient
    private var handler: Handler?
    private var phoneNumber = ""

    /// Called with the Layer `publicToken` once Link succeeds. Set by the auth model.
    var onPublicToken: (String) async -> Void = { _ in }

    var errorMessage: String?
    var isLinking = false

    init(client: ConvexClient) {
        self.client = client
    }

    func clearError() {
        errorMessage = nil
    }

    /// Begin Layer login for `phoneNumber` (any format; normalized to E.164).
    func startLogin(phoneNumber rawPhone: String) async {
        guard !isLinking else { return }
        phoneNumber = Self.e164(rawPhone)
        isLinking = true
        errorMessage = nil

        do {
            let session: LayerSessionResult = try await client.action(
                "plaid:createLayerSession",
                with: [:]
            )

            var configuration = LinkTokenConfiguration(
                token: session.linkToken,
                onSuccess: { [weak self] success in
                    Task { await self?.handleSuccess(success) }
                }
            )
            configuration.noLoadingState = true
            configuration.showGradientBackground = false
            // Layer prefill: on LAYER_READY, submit the phone so Plaid can match a
            // returning user and skip the manual phone-entry screen.
            configuration.onEvent = { [weak self] event in
                Task { @MainActor in self?.handleEvent(event) }
            }
            configuration.onExit = { [weak self] exit in
                Task { @MainActor in self?.handleExit(exit) }
            }

            switch Plaid.create(configuration) {
            case let .failure(error):
                isLinking = false
                errorMessage = error.localizedDescription

            case let .success(handler):
                self.handler = handler
                guard let presenter = PlaidPresentationContext.topViewController() else {
                    self.handler = nil
                    isLinking = false
                    errorMessage = "ExpenseOS could not find a screen to present Plaid Link."
                    return
                }
                handler.open(presentUsing: .viewController(presenter))
            }
        } catch {
            isLinking = false
            errorMessage = error.localizedDescription
            DiagnosticsCenter.shared.reportLinkError(error.localizedDescription)
        }
    }

    private func handleEvent(_ event: LinkEvent) {
        // EventName carries an `unknown(String)` case, so it isn't Equatable —
        // pattern-match rather than `==`.
        guard case .layerReady = event.eventName, !phoneNumber.isEmpty else { return }
        handler?.submit(data: LayerSubmission(phoneNumber: phoneNumber))
    }

    private func handleSuccess(_ success: LinkSuccess) async {
        handler = nil
        await onPublicToken(success.publicToken)
        isLinking = false
    }

    private func handleExit(_ exit: LinkExit) {
        handler = nil
        isLinking = false
        if let error = exit.error {
            errorMessage = error.localizedDescription
        }
    }

    /// Best-effort E.164: keep a leading `+`, strip other non-digits, and assume
    /// US (+1) for a bare 10-digit number (covers the sandbox test number).
    private static func e164(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        let hasPlus = trimmed.hasPrefix("+")
        let digits = trimmed.filter(\.isNumber)
        if hasPlus { return "+" + digits }
        if digits.count == 10 { return "+1" + digits }
        return "+" + digits
    }

    private struct LayerSessionResult: Decodable {
        let linkToken: String
    }
}

/// Minimal `SubmissionData` carrying the phone number for Layer prefill. LinkKit
/// exposes `SubmissionData` only as a protocol, so we supply a conforming value.
private struct LayerSubmission: SubmissionData {
    var phoneNumber: String?
    var dateOfBirth: String?
}

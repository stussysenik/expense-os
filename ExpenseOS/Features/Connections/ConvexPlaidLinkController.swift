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
    }

    private struct ExchangeResult: Decodable {
        let itemId: String
    }
}

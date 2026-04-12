import Foundation
import ExpenseOSCore
import LinkKit
import Observation
import SwiftUI

@MainActor
@Observable
final class PlaidLinkController {
    private let configuration: BackendRuntimeConfiguration?
    private(set) var handler: (any Handler)?

    var isShowingLink = false
    var errorMessage: String?
    var isLinking = false

    init(configuration: BackendRuntimeConfiguration?) {
        self.configuration = configuration
    }

    var canConnect: Bool {
        configuration != nil
    }

    func startLink(onLinked: @escaping @MainActor () async -> Void) async {
        guard !isLinking else {
            return
        }

        guard let configuration else {
            errorMessage = "Live bank connection is not configured on this build."
            return
        }

        isLinking = true
        errorMessage = nil

        do {
            let backendClient = PlaidBackendClient(configuration: configuration)
            let linkTokenResponse = try await backendClient.createLinkToken()

            var linkConfiguration = LinkTokenConfiguration(
                token: linkTokenResponse.linkToken,
                onSuccess: { [weak self] success in
                    Task {
                        await self?.handleSuccess(
                            success,
                            backendClient: backendClient,
                            onLinked: onLinked
                        )
                    }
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
                isShowingLink = true
            }
        } catch {
            isLinking = false
            errorMessage = error.localizedDescription
        }
    }

    func clearError() {
        errorMessage = nil
    }

    private func handleSuccess(
        _ success: LinkSuccess,
        backendClient: PlaidBackendClient,
        onLinked: @escaping @MainActor () async -> Void
    ) async {
        do {
            _ = try await backendClient.exchangePublicToken(success.publicToken)
            handler = nil
            isLinking = false
            isShowingLink = false
            await onLinked()
        } catch {
            handler = nil
            isLinking = false
            isShowingLink = false
            errorMessage = error.localizedDescription
        }
    }

    private func handleExit(_ exit: LinkExit) {
        handler = nil
        isLinking = false
        isShowingLink = false

        if let error = exit.error {
            errorMessage = error.localizedDescription
        }
    }
}

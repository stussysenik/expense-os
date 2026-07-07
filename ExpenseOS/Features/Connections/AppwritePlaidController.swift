import ExpenseOSCore
import Foundation
import LinkKit
import Observation
import UIKit

@MainActor
@Observable
final class AppwritePlaidController {
    private let functionClient: AppwriteFunctionClient
    private var handler: Handler?
    private let createLinkTokenID: String
    private let exchangePublicTokenID: String

    var errorMessage: String?
    var isLinking = false

    var canConnect: Bool { true }

    init(
        functionClient: AppwriteFunctionClient,
        createLinkTokenID: String = AppConfig.Functions.plaidCreateLinkToken,
        exchangePublicTokenID: String = AppConfig.Functions.plaidExchangePublicToken
    ) {
        self.functionClient = functionClient
        self.createLinkTokenID = createLinkTokenID
        self.exchangePublicTokenID = exchangePublicTokenID
    }

    func startLink(onLinked: @escaping @MainActor () async -> Void) async {
        guard !isLinking else { return }

        isLinking = true
        errorMessage = nil

        do {
            let linkToken = try await fetchLinkToken()
            var linkConfiguration = LinkTokenConfiguration(
                token: linkToken,
                onSuccess: { [weak self] success in
                    Task { await self?.handleSuccess(success, onLinked: onLinked) }
                }
            )
            linkConfiguration.noLoadingState = true
            linkConfiguration.showGradientBackground = false
            linkConfiguration.onExit = { [weak self] exit in
                Task { @MainActor in self?.handleExit(exit) }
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

    private func fetchLinkToken() async throws -> String {
        let data = try await functionClient.execute(functionID: createLinkTokenID)
        let result = try JSONDecoder().decode(LinkTokenResult.self, from: data)
        return result.linkToken
    }

    private func handleSuccess(
        _ success: LinkSuccess,
        onLinked: @escaping @MainActor () async -> Void
    ) async {
        do {
            _ = try await functionClient.execute(
                functionID: exchangePublicTokenID,
                body: ["publicToken": success.publicToken]
            )
            handler = nil
            isLinking = false
            await onLinked()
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
}

enum PlaidPresentationContext {
    @MainActor
    static func topViewController() -> UIViewController? {
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }

        let rootViewController = activeScene?
            .windows
            .first { $0.isKeyWindow }?
            .rootViewController

        return topViewController(from: rootViewController)
    }

    @MainActor
    private static func topViewController(from viewController: UIViewController?) -> UIViewController? {
        if let navigationController = viewController as? UINavigationController {
            return topViewController(from: navigationController.visibleViewController)
        }

        if let tabBarController = viewController as? UITabBarController {
            return topViewController(from: tabBarController.selectedViewController)
        }

        if let presentedViewController = viewController?.presentedViewController {
            return topViewController(from: presentedViewController)
        }

        return viewController
    }
}

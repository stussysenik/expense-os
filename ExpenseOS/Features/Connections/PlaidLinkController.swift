import Foundation
import ExpenseOSCore
import LinkKit
import Observation
import UIKit

@MainActor
@Observable
final class PlaidLinkController {
    private let configuration: BackendRuntimeConfiguration?
    private var handler: Handler?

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

    private func handleSuccess(
        _ success: LinkSuccess,
        backendClient: PlaidBackendClient,
        onLinked: @escaping @MainActor () async -> Void
    ) async {
        do {
            _ = try await backendClient.exchangePublicToken(success.publicToken)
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
}

private enum PlaidPresentationContext {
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

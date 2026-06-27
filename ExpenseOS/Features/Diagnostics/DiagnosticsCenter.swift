import Foundation
import Observation

/// A single place the app reports runtime health into, so the Diagnostics screen
/// can show what's actually happening — connection state, retry pressure, the last
/// error, and the Plaid posture — without those models having to know the screen
/// exists. Live models (`ConvexSpikeModel`, `ConvexPlaidLinkController`) push facts
/// in; `DiagnosticsView` reads them out.
@MainActor
@Observable
final class DiagnosticsCenter {
    static let shared = DiagnosticsCenter()
    private init() {}

    // MARK: Convex connection (reported by ConvexSpikeModel)

    enum ConvexState: String {
        case idle, connecting, connected, retrying, failed
    }

    private(set) var convexState: ConvexState = .idle
    private(set) var lastSnapshotAt: Date?
    private(set) var retryAttempt = 0
    private(set) var lastConvexError: String?

    func report(convexState: ConvexState) {
        self.convexState = convexState
    }

    func reportSnapshot() {
        convexState = .connected
        lastSnapshotAt = Date()
        retryAttempt = 0
        lastConvexError = nil
    }

    func reportConvexFailure(_ message: String, attempt: Int, terminal: Bool) {
        convexState = terminal ? .failed : .retrying
        retryAttempt = attempt
        lastConvexError = message
    }

    // MARK: Plaid posture (reported by the link flow or the health probe)

    /// "live" once real credentials are configured server-side, "mock" otherwise.
    private(set) var plaidMode: String?
    /// "sandbox" / "development" / "production" — server's `PLAID_ENV`.
    private(set) var plaidEnv: String?
    private(set) var lastLinkError: String?

    func reportPlaid(mode: String?, env: String? = nil) {
        if let mode { plaidMode = mode }
        if let env { plaidEnv = env }
    }

    func reportLinkError(_ message: String?) {
        lastLinkError = message
    }
}

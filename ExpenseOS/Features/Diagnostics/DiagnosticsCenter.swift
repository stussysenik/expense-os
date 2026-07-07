import Foundation
import Observation

/// A single place the app reports runtime health into, so a diagnostics screen
/// can show what's actually happening — connection state, the last error, and
/// Plaid posture — without those models having to know the screen exists.
@MainActor
@Observable
final class DiagnosticsCenter {
    static let shared = DiagnosticsCenter()
    private init() {}

    // MARK: Plaid posture (reported by the link flow)

    private(set) var plaidMode: String?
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

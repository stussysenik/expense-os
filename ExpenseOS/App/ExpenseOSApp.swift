import SwiftUI

@main
struct ExpenseOSApp: App {

    init() {
        silenceConstraintWarnings()
    }

    var body: some Scene {
        WindowGroup {
            ExpenseOSRootView()
        }
    }

    /// Quiet the noisy `UIViewAlertForUnsatisfiableConstraints` console logs via the
    /// documented private default. (Previously this tried to hot-patch the symbol in
    /// memory with `mprotect` — which faults with SIGBUS under iOS code-signing/W^X.)
    private func silenceConstraintWarnings() {
        UserDefaults.standard.set(false, forKey: "_UIConstraintBasedLayoutLogUnsatisfiable")
    }
}

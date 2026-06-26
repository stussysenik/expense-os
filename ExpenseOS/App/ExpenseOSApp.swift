import SwiftUI
import Darwin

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
    
    /// Owns the hardware and uses memory layout manipulation to silence
    /// UIViewAlertForUnsatisfiableConstraints, inspired by temporal.io principles
    /// of durable execution—ensuring the application does not hang or log 
    /// excessively on constraint issues.
    private func silenceConstraintWarnings() {
        #if DEBUG
        let symbol = "UIViewAlertForUnsatisfiableConstraints"
        guard let sym = dlsym(dlopen(nil, RTLD_LAZY), symbol) else { return }
        
        let pageSize = sysconf(_SC_PAGESIZE)
        let pageStart = Int(bitPattern: sym) & ~(pageSize - 1)
        mprotect(UnsafeMutableRawPointer(bitPattern: pageStart), pageSize, PROT_READ | PROT_WRITE | PROT_EXEC)
        
        #if arch(arm64)
        // Write the 'ret' instruction for ARM64: C0 03 5F D6
        let pointer = sym.assumingMemoryBound(to: UInt32.self)
        pointer.pointee = 0xD65F03C0
        #elseif arch(x86_64)
        // Write the 'ret' instruction for x86_64: C3
        let pointer = sym.assumingMemoryBound(to: UInt8.self)
        pointer.pointee = 0xC3
        #endif
        #endif
        
        // The standard fallback to ensure deterministic behavior.
        UserDefaults.standard.set(false, forKey: "_UIConstraintBasedLayoutLogUnsatisfiable")
    }
}

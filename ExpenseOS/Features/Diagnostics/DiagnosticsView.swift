import ConvexMobile
import ExpenseOSCore
import SwiftUI
import UIKit

/// Runs a one-shot `health:diagnostics` probe and surfaces the server's Plaid
/// posture + reachability. Kept off the main models so the screen owns its own
/// request lifecycle.
@MainActor
@Observable
final class DiagnosticsModel {
    struct HealthReport: Decodable, Equatable {
        let ok: Bool
        let runtime: String
        let userCount: Double
        let plaidConfigured: Bool
        let plaidEnv: String
        let serverTime: Double
    }

    // ConvexClient isn't Sendable upstream; mirrors the other models' contract.
    nonisolated(unsafe) private let client: ConvexClient
    private(set) var report: HealthReport?
    private(set) var healthError: String?
    private(set) var isChecking = false

    init(client: ConvexClient) {
        self.client = client
    }

    func runHealthCheck() async {
        isChecking = true
        healthError = nil
        defer { isChecking = false }
        do {
            let values = client
                .subscribe(to: "health:diagnostics", yielding: HealthReport.self)
                .values
            // One-shot: take the first emission, then drop the subscription.
            for try await report in values {
                self.report = report
                DiagnosticsCenter.shared.reportPlaid(
                    mode: report.plaidConfigured ? "live" : "mock",
                    env: report.plaidEnv
                )
                break
            }
        } catch {
            healthError = error.localizedDescription
        }
    }
}

/// "Can I see everything from the app?" — yes. This is the window into runtime
/// health: Convex connection, server reachability, Plaid live-vs-mock, the
/// environment the build points at, the app-group container (the known
/// provisioning landmine), and a one-tap dump you can paste when something's off.
struct DiagnosticsView: View {
    let email: String
    let token: String

    @State private var model: DiagnosticsModel
    private var center: DiagnosticsCenter { .shared }

    init(client: ConvexClient, token: String, email: String) {
        self.email = email
        self.token = token
        _model = State(wrappedValue: DiagnosticsModel(client: client))
    }

    var body: some View {
        Form {
            convexSection
            plaidSection
            environmentSection
            storageSection
            authSection
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Copy dump", systemImage: "doc.on.doc") { copyDump() }
                    .accessibilityIdentifier("diagnostics.copy")
            }
        }
        .task { await model.runHealthCheck() }
        .accessibilityIdentifier("diagnostics")
    }

    // MARK: Sections

    private var convexSection: some View {
        Section("Convex") {
            statusRow("Connection", convexStateText, tint: convexTint)
            if let last = center.lastSnapshotAt {
                LabeledContent("Last snapshot", value: last.formatted(.relative(presentation: .named)))
            }
            LabeledContent("Retries", value: "\(center.retryAttempt) / 6")
            if let error = center.lastConvexError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }

            if let report = model.report {
                statusRow("Server reachable", "ok · \(Int(report.userCount)) users · \(report.runtime)", tint: .green)
            } else if let healthError = model.healthError {
                statusRow("Server reachable", healthError, tint: .red)
            } else if model.isChecking {
                HStack { Text("Server reachable"); Spacer(); ProgressView() }
            }

            Button("Run health check") { Task { await model.runHealthCheck() } }
                .disabled(model.isChecking)
                .accessibilityIdentifier("diagnostics.healthcheck")
        }
    }

    private var plaidSection: some View {
        Section("Plaid") {
            statusRow("Mode", center.plaidMode ?? "unknown", tint: plaidModeTint)
            statusRow("Environment", (center.plaidEnv ?? "unknown").uppercased(), tint: plaidEnvTint)
            if center.plaidMode == "mock" {
                Text("Using deterministic mock data — no live credentials configured server-side.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let error = center.lastLinkError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private var environmentSection: some View {
        Section("Environment") {
            LabeledContent("Convex URL") { monospaced(Self.convexURL) }
            LabeledContent("Backend") { monospaced(Self.backendText) }
            LabeledContent("App version", value: Self.appVersion)
        }
    }

    private var storageSection: some View {
        Section("Storage") {
            statusRow(
                "App group container",
                Self.appGroupResolved ? "resolved" : "not provisioned",
                tint: Self.appGroupResolved ? .green : .red
            )
            if !Self.appGroupResolved {
                Text("Shared snapshot falls back to local storage — the widget can't read live data.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var authSection: some View {
        Section("Session") {
            LabeledContent("Email", value: email)
            statusRow("Token", token.isEmpty ? "missing" : "present (\(token.count) chars)",
                      tint: token.isEmpty ? .red : .green)
        }
    }

    // MARK: Row helpers

    private func statusRow(_ label: String, _ value: String, tint: Color) -> some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(value).foregroundStyle(.secondary)
            }
        }
    }

    private func monospaced(_ text: String) -> some View {
        Text(text)
            .font(.footnote.monospaced())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    // MARK: Derived values

    private var convexStateText: String { center.convexState.rawValue.capitalized }

    private var convexTint: Color {
        switch center.convexState {
        case .connected: .green
        case .connecting, .retrying: .orange
        case .failed: .red
        case .idle: .gray
        }
    }

    private var plaidModeTint: Color {
        switch center.plaidMode {
        case "live": .green
        case "mock": .orange
        default: .gray
        }
    }

    private var plaidEnvTint: Color {
        switch center.plaidEnv {
        case "production": .green
        case "sandbox", "development": .orange
        default: .gray
        }
    }

    // MARK: Static environment facts

    private static var convexURL: String { AppConfig.convexDeploymentURL() }

    private static var backendText: String {
        if let config = AppConfig.backendConfiguration() {
            "live · \(config.baseURL.absoluteString)"
        } else {
            "mock (off)"
        }
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private static var appGroupResolved: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroupID) != nil
    }

    // MARK: Copy

    private func copyDump() {
        var lines: [String] = ["ExpenseOS diagnostics"]
        lines.append("convex.state=\(center.convexState.rawValue)")
        lines.append("convex.retries=\(center.retryAttempt)")
        if let last = center.lastSnapshotAt { lines.append("convex.lastSnapshot=\(last.ISO8601Format())") }
        if let error = center.lastConvexError { lines.append("convex.error=\(error)") }
        if let report = model.report {
            lines.append("server.ok=\(report.ok) users=\(Int(report.userCount)) runtime=\(report.runtime)")
        }
        if let healthError = model.healthError { lines.append("server.error=\(healthError)") }
        lines.append("plaid.mode=\(center.plaidMode ?? "unknown")")
        lines.append("plaid.env=\(center.plaidEnv ?? "unknown")")
        lines.append("env.convexURL=\(Self.convexURL)")
        lines.append("env.backend=\(Self.backendText)")
        lines.append("env.appVersion=\(Self.appVersion)")
        lines.append("storage.appGroupResolved=\(Self.appGroupResolved)")
        lines.append("session.email=\(email)")
        lines.append("session.token=\(token.isEmpty ? "missing" : "present")")
        UIPasteboard.general.string = lines.joined(separator: "\n")
    }
}

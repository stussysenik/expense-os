import Observation
import SwiftUI
import ExpenseOSCore

struct DashboardView: View {
    @Bindable var model: DashboardModel
    @Bindable var plaidLinkController: AppwritePlaidController
    var onOpenSettings: () -> Void = {}

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = model.snapshot {
                    ScrollView {
                        VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                            DashboardHeroCardView(snapshot: snapshot)

                            if let errorMessage = model.errorMessage {
                                ContentUnavailableView(
                                    "Sync needs attention",
                                    systemImage: "wifi.exclamationmark",
                                    description: Text(errorMessage)
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                Text("Cards")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("dashboard.institutions.heading")

                                VStack(spacing: 0) {
                                    ForEach(snapshot.institutions) { institution in
                                        InstitutionCardView(institution: institution)

                                        if institution.id != snapshot.institutions.last?.id {
                                            Divider()
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                Text("Scores")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("dashboard.scores.heading")

                                VStack(spacing: 0) {
                                    ForEach(snapshot.scores) { score in
                                        ScoreCardView(score: score)

                                        if score.id != snapshot.scores.last?.id {
                                            Divider()
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, AppTheme.outerPadding)
                        .padding(.vertical, 20)
                    }
                    .background(AppTheme.dashboardBackground.ignoresSafeArea())
                    .refreshable {
                        await model.refresh()
                    }
                } else {
                    ProgressView("Loading balances…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppTheme.dashboardBackground.ignoresSafeArea())
                }
            }
            .navigationTitle("ExpenseOS")
            .toolbar {
                if plaidLinkController.canConnect {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(plaidLinkController.isLinking ? "Connecting…" : "Connect") {
                            Task {
                                await plaidLinkController.startLink {
                                    await model.refresh()
                                }
                            }
                        }
                        .disabled(plaidLinkController.isLinking)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") {
                        onOpenSettings()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task {
                            await model.refresh()
                        }
                    }
                    .disabled(model.isRefreshing)
                }
            }
        }
        .task {
            model.start()
        }
        .onDisappear {
            model.stop()
        }
        .alert("Connection issue", isPresented: connectAlertIsPresented) {
            Button("OK", role: .cancel) {
                plaidLinkController.clearError()
            }
        } message: {
            Text(plaidLinkController.errorMessage ?? "Unknown connection error.")
        }
    }

    private var connectAlertIsPresented: Binding<Bool> {
        Binding(
            get: {
                plaidLinkController.errorMessage != nil
            },
            set: { shouldPresent in
                if !shouldPresent {
                    plaidLinkController.clearError()
                }
            }
        )
    }
}

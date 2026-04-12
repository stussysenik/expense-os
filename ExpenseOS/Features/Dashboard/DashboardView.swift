import Observation
import SwiftUI
import ExpenseOSCore

struct DashboardView: View {
    @Bindable var model: DashboardModel
    @Bindable var plaidLinkController: PlaidLinkController
    var onOpenSettings: () -> Void = {}
    var onConnectionConfigured: (ConnectionSettings) -> Void = { _ in }

    @State private var isShowingQuickConnect = false
    @State private var selectedInstitution: ConnectedInstitution?

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = model.snapshot {
                    ScrollView {
                        VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                            DashboardHeroCardView(snapshot: snapshot)

                            connectBankCard

                            if let errorMessage = model.errorMessage {
                                ContentUnavailableView(
                                    "Sync needs attention",
                                    systemImage: "wifi.exclamationmark",
                                    description: Text(errorMessage)
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            // Cards section — horizontal scroll of mini cards
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Cards")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("dashboard.institutions.heading")

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(snapshot.institutions) { institution in
                                            MiniCardView(institution: institution)
                                                .onTapGesture {
                                                    selectedInstitution = institution
                                                }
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
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        handleConnectTapped()
                    } label: {
                        Label {
                            Text(plaidLinkController.isLinking ? "Connecting…" : "Connect")
                        } icon: {
                            PhosphorIcon.CreditCard()
                                .fill(.tint)
                                .frame(width: 18, height: 18)
                        }
                    }
                    .disabled(plaidLinkController.isLinking)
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
        .sheet(isPresented: $isShowingQuickConnect) {
            QuickConnectSheet(
                onConfigured: { settings in
                    isShowingQuickConnect = false
                    onConnectionConfigured(settings)
                },
                onCancel: {
                    isShowingQuickConnect = false
                }
            )
        }
        .sheet(item: $selectedInstitution) { institution in
            NavigationStack {
                ScrollView {
                    InstitutionCardView(institution: institution)
                        .padding(.horizontal, AppTheme.outerPadding)
                }
                .navigationTitle(institution.displayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { selectedInstitution = nil }
                    }
                }
            }
        }
        .background {
            if let handler = plaidLinkController.handler {
                Color.clear
                    .plaidLink(isPresented: $plaidLinkController.isShowingLink, handler: handler)
            }
        }
    }

    private var connectBankCard: some View {
        Button {
            handleConnectTapped()
        } label: {
            HStack(spacing: 12) {
                PhosphorIcon.CreditCard()
                    .fill(.white)
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Your Bank")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(
                        plaidLinkController.canConnect
                            ? "Link an account to see live data"
                            : "Set up backend to link your accounts"
                    )
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(AppTheme.cardPadding)
            .background(.tint, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))
        }
        .disabled(plaidLinkController.isLinking)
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

    private func handleConnectTapped() {
        if plaidLinkController.canConnect {
            Task {
                await plaidLinkController.startLink {
                    await model.refresh()
                }
            }
        } else {
            isShowingQuickConnect = true
        }
    }
}

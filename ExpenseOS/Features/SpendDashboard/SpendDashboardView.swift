import SwiftUI
import ExpenseOSCore

struct SpendDashboardView: View {
    @Bindable var model: SpendDashboardModel
    var onOpenSettings: () -> Void = {}

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = model.snapshot {
                    ScrollView {
                        VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                            SpendHeroCardView(snapshot: snapshot)

                            if let errorMessage = model.errorMessage {
                                ContentUnavailableView(
                                    "Sync needs attention",
                                    systemImage: "wifi.exclamationmark",
                                    description: Text(errorMessage)
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                Text("Categories")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("spend.categories.heading")

                                VStack(spacing: 0) {
                                    ForEach(snapshot.categories) { category in
                                        CategoryRowView(
                                            category: category,
                                            currencyCode: snapshot.rollup.currencyCode
                                        )

                                        if category.id != snapshot.categories.last?.id {
                                            Divider()
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                Text("Accounts")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("spend.accounts.heading")

                                VStack(spacing: 0) {
                                    ForEach(snapshot.institutions) { institution in
                                        SpendInstitutionRowView(institution: institution)

                                        if institution.id != snapshot.institutions.last?.id {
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
                    ProgressView("Loading transactions...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppTheme.dashboardBackground.ignoresSafeArea())
                }
            }
            .navigationTitle("ExpenseOS")
            .toolbar {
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
    }
}

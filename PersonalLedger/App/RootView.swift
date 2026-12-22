import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter()

    var body: some View {
        ZStack(alignment: .bottom) {
            if let bootError = app.bootError {
                databaseErrorView(bootError)
            } else {
                TabView(selection: Binding(
                    get: { router.selectedTab },
                    set: { router.selectTab($0) }
                )) {
                    billsTab
                        .tabItem { Label("明细", systemImage: "list.bullet.rectangle.portrait") }
                        .tag(AppTab.bills)
                    analyticsTab
                        .tabItem { Label("图表", systemImage: "chart.bar.xaxis") }
                        .tag(AppTab.stats)
                    entryTab
                        .tabItem { Label("记一笔", systemImage: "plus.circle.fill") }
                        .tag(AppTab.entry)
                    manageTab
                        .tabItem { Label("我的", systemImage: "slider.horizontal.3") }
                        .tag(AppTab.manage)
                }
                .tint(Color.accentColor)
                // UINavigationBar caches its localized title for the lifetime
                // of a stack. Rebuilding the tab roots when the app language
                // actually changes makes every visible navigation title switch
                // at once while keeping AppRouter's tab selection.
                .id("root-\(app.locale.identifier)")
                .disabled(app.appLock.isLocked)
                .accessibilityHidden(app.appLock.isLocked)
            }

            if let toast = app.toastMessage {
                Text(L10n.localized(toast))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Color(red: 0.10, green: 0.14, blue: 0.13).opacity(0.94),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 78)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("root.toast")
            }

            if app.appLock.isLocked, app.bootError == nil {
                AppLockScreen()
                    .zIndex(10)
            }
            if scenePhase != .active {
                PrivacyShieldView()
                    .zIndex(20)
            }
        }
        .environment(router)
        .environment(\.locale, app.locale)
        .preferredColorScheme(preferredColorScheme)
        .animation(.easeInOut(duration: 0.2), value: app.toastToken)
        .task(id: app.toastToken) {
            guard let message = app.toastMessage else { return }
            // A filter explanation is longer than a two-word confirmation.
            // Keep it readable after the tab transition has finished.
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled, app.toastMessage == message else { return }
            app.toastMessage = nil
        }
        .task {
            app.autoBackup.appDidBecomeActive()
        }
        .task {
            // Entitlement observation stays alive for the reusable StoreKit
            // infrastructure, but no launch / foreground / backup path waits
            // for it. All current features are available without it.
            await app.pro.start()
        }
        .onChange(of: app.locale) { _, _ in
            // Changing the interface language rebuilds the tab roots (see the
            // `.id("root-…")` above). The 我的 stack used to reset with that
            // rebuild; keep that behaviour now that its path is router-owned.
            router.managePath.removeAll()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                app.appLock.appDidBecomeActive()
                app.autoBackup.appDidBecomeActive()
            case .background:
                app.appLock.appDidEnterBackground()
                app.autoBackup.appDidEnterBackground()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }

    private var billsTab: some View {
        BillsTabView()
    }
    private var analyticsTab: some View {
        NavigationStack(path: Binding(
            get: { router.analyticsPath },
            set: { router.analyticsPath = $0 }
        )) {
            AnalyticsView()
                .navigationDestination(for: BillsRoute.self) { route in
                    BillsRouteDestinationView(route: route)
                }
        }
    }
    private var entryTab: some View {
        EntryTabView()
    }
    private var manageTab: some View {
        NavigationStack(path: Binding(
            get: { router.managePath },
            set: { router.managePath = $0 }
        )) {
            ManageHomeView()
                .navigationDestination(for: BillsRoute.self) { route in
                    BillsRouteDestinationView(route: route)
                }
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch app.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    private func databaseErrorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text("无法打开本地账本")
                .font(.title2.bold())
            Text(L10n.localized(message))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("账页不会因此删除或重建你的原始数据文件。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }
}

private struct BillsTabView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.billsPath) {
            LedgerHomeView()
                .navigationDestination(for: BillsRoute.self) { route in
                    BillsRouteDestinationView(route: route)
                }
        }
    }
}

/// Single destination mapping for both 明细 and 图表 NavigationStacks.
struct BillsRouteDestinationView: View {
    @Environment(AppModel.self) private var app
    let route: BillsRoute

    @ViewBuilder
    var body: some View {
        switch route {
        case .search(let filter):
            SearchView(initialFilter: filter)
                // NavigationStack can reuse a destination when only its route
                // value changes; a new filter needs fresh search state.
                .id(filter)
        case .detail(let id):
            TransactionDetailView(transactionId: id)
                .id("detail-\(id)")
        case .edit(let id):
            EntryEditorView(mode: .edit(id))
                .id("edit-\(id)")
        case .financialReview(let entry):
            FinancialReviewView(entry: entry, clock: app.reviewClock)
        case .reviewBills(let context):
            FinancialReviewBillsView(context: context)
        }
    }
}

private struct EntryTabView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        EntryFlowView()
            .id(router.entrySessionId)
    }
}

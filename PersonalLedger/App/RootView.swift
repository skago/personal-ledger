import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter()
    /// Only engage the App Switcher privacy shield after the app has reached
    /// `.active` at least once. During cold launch `scenePhase` starts as
    /// `.inactive`, which previously flashed `PrivacyShieldView` (icon + blank
    /// canvas) on top of the opening Ledger screen.
    @State private var hasBeenActiveOnce = false

    private var navigationDock: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                tab(.bills, "明细", "list.bullet.rectangle")
                tab(.stats, "图表", "chart.pie")
                tab(.manage, "我的", "person")
            }
            .background(Color.ledgerSageSoft, in: Capsule())
            if router.showsQuickEntry {
                Button {
                    guard !app.appLock.isLocked, !router.isPresentingEntry else { return }
                    router.openNewEntry()
                } label: {
                    Label("记一笔", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .frame(minWidth: 78, maxWidth: 116, minHeight: 56)
                        .foregroundStyle(.white)
                        .background(Color.accentColor, in: Capsule())
                }
                .accessibilityIdentifier("root.quickEntryButton")
            }
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(Color.ledgerCanvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("root.dock")
    }

    private func tab(_ page: AppTab, _ title: LocalizedStringKey, _ icon: String) -> some View {
        let selected = router.selectedTab == page
        return Button { router.selectTab(page) } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).symbolVariant(selected ? .fill : .none).font(.title3)
                Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? Color.accentColor : .primary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("root.tab.\(page)")
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let bootError = app.bootError {
                databaseErrorView(bootError)
            } else {
                VStack(spacing: 0) {
                    TabView(selection: Binding(get: { router.selectedTab }, set: { router.selectTab($0) })) {
                        billsTab.toolbar(.hidden, for: .tabBar).tag(AppTab.bills)
                        analyticsTab.toolbar(.hidden, for: .tabBar).tag(AppTab.stats)
                        manageTab.toolbar(.hidden, for: .tabBar).tag(AppTab.manage)
                    }
                    .frame(maxHeight: .infinity)
                    navigationDock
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
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: app.toastStyle.symbolName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(app.toastStyle.tint)
                        .accessibilityHidden(true)
                    Text(verbatim: toast)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("root.toast")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.ledgerCard,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.ledgerHeroBorder, lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.10), radius: 14, y: 5)
                .padding(.horizontal, 24)
                .padding(.bottom, 78)
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if app.appLock.isLocked, app.bootError == nil {
                AppLockScreen()
                    .zIndex(10)
            }
            if hasBeenActiveOnce, scenePhase != .active {
                PrivacyShieldView()
                    .zIndex(20)
            }
        }
        .environment(router)
        .environment(\.locale, app.locale)
        .preferredColorScheme(preferredColorScheme)
        .sheet(isPresented: Binding(
            get: { router.isPresentingEntry },
            set: { router.isPresentingEntry = $0 }
        )) {
            EntryTabView()
                .presentationDetents([.fraction(0.78), .large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
                .environment(app)
                .environment(router)
                .environment(\.locale, app.locale)
                .preferredColorScheme(preferredColorScheme)
        }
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
        .task(priority: .utility) {
            await app.prewarmSecondaryTabsIfNeeded()
        }
        .onChange(of: app.locale) { _, _ in
            // Changing the interface language rebuilds the tab roots (see the
            // `.id("root-…")` above). The 我的 stack used to reset with that
            // rebuild; keep that behaviour now that its path is router-owned.
            router.managePath.removeAll()
        }
        .onAppear {
            if scenePhase == .active {
                hasBeenActiveOnce = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                hasBeenActiveOnce = true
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
            Text("社区记账不会因此删除或重建你的原始数据文件。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ledgerCanvas)
    }
}

private extension ToastStyle {
    var symbolName: String {
        switch self {
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .failure: "xmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .success: .accentColor
        case .info: .secondary
        case .warning: .orange
        case .failure: .red
        }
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

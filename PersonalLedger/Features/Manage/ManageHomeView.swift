import SwiftUI

enum ManageRoute: Hashable {
    case favorites
    case merchants
    case categories
    case tags
    case data
    case dataAction(DataManagementView.StartAction)
    case automatic
    case language
    case currency
    case security
    case appearance
    case help
    case about
    case bills(BillsRoute)
}

struct ManageHomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @State private var loadedSnapshot: ManageCounts?
    @State private var loadedVersion: Int?
    @State private var overviewReloadToken = 0

    private struct OverviewLoadKey: Equatable {
        let version: Int
        let token: Int
    }

    private var activeSnapshot: ManageCounts? {
        if let cached = app.cachedManageOverview() {
            return cached
        }
        return loadedVersion == app.dataVersion ? loadedSnapshot : nil
    }

    @State private var expanded: String? = "entry"

    private func group<Rows: View>(_ key: String, _ title: LocalizedStringKey, _ icon: String,
                                   @ViewBuilder rows: () -> Rows) -> some View {
        Section {
            Button { withAnimation(.easeInOut(duration: 0.2)) { expanded = expanded == key ? nil : key } } label: {
                HStack {
                    Label(title, systemImage: icon).font(.headline)
                    Spacer()
                    if key == "data", let snapshot = activeSnapshot {
                        Text(L10n.localized("共 \(snapshot.transactionCount) 笔"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Image(systemName: expanded == key ? "chevron.up" : "chevron.down").font(.caption)
                }.frame(minHeight: 38).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("manage.group.\(key)")
            .accessibilityValue(expanded == key ? Text("已展开") : Text("已折叠"))
            if expanded == key { rows() }
        }.listRowBackground(Color.ledgerCard)
    }

    private func row(_ route: ManageRoute, _ title: LocalizedStringKey, _ icon: String, _ id: String) -> some View {
        NavigationLink(value: route) {
            HStack {
                Label(title, systemImage: icon).font(.body).frame(minHeight: 34)
                if let counts = activeSnapshot {
                    Spacer()
                    switch route {
                    case .categories: Text(counts.categoryCount, format: .number)
                    case .tags: Text(counts.tagCount, format: .number)
                    case .merchants: Text(counts.merchantCount, format: .number)
                    default: EmptyView()
                    }
                }
            }.foregroundStyle(.primary)
        }.accessibilityIdentifier("manage.\(id)")
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "externaldrive").foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading) {
                        Text("上次备份").font(.subheadline)
                        if let date = app.backupReminder.lastIndependentBackupAt {
                            Text(date, style: .date).font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("尚未备份").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("立即备份") { router.managePath.append(.dataAction(.backup)) }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .accessibilityIdentifier("manage.backup")
                }.padding(.vertical, 3)
            }.listRowBackground(Color.ledgerCard)
            group("entry", "记账与分类", "square.stack.3d.up") {
                row(.favorites, "常用分类", "heart", "favorites")
                row(.merchants, "常用商户", "storefront", "merchants")
                row(.categories, "分类管理", "square.grid.2x2", "categories")
                row(.tags, "标签管理", "tag", "tags")
            }
            group("data", "数据管理", "externaldrive") {
                row(.dataAction(.importCSV), "导入 CSV 账单…", "square.and.arrow.down", "import")
                row(.dataAction(.exportCSV), "导出全部账单为 CSV…", "square.and.arrow.up", "export")
                row(.data, "备份与恢复", "arrow.clockwise", "data")
                row(.automatic, "自动备份", "clock.arrow.circlepath", "automatic")
            }
            group("settings", "应用设置", "gearshape") {
                row(.currency, "货币与汇率", "banknote", "currency")
                row(.language, "语言", "globe", "language")
                row(.appearance, "外观与偏好", "circle.lefthalf.filled", "appearance")
                row(.security, "应用锁", "lock.shield", "security")
                row(.about, "关于社区记账", "info.circle", "about")
            }
            Section {
                row(.help, "帮助与反馈", "questionmark.circle", "help")
            }.listRowBackground(Color.ledgerCard)
        }
        .ledgerGroupedList()
        .listSectionSpacing(12)
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(for: ManageRoute.self) { route in
            destination(for: route)
        }
        .task(id: OverviewLoadKey(version: app.dataVersion, token: overviewReloadToken)) {
            await loadCounts()
        }
        .onAppear {
            if activeSnapshot == nil {
                overviewReloadToken &+= 1
            }
        }
        .refreshable {
            await loadCounts(force: true)
        }
    }

    @ViewBuilder
    private func destination(for route: ManageRoute) -> some View {
        switch route {
        case .favorites:
            FavoriteCategoriesEditorView()
        case .merchants:
            MerchantPresetListView()
        case .categories:
            CategoryListView()
        case .tags:
            TagListView()
        case .automatic:
            AutoBackupSettingsView()
        case .dataAction(let action):
            DataManagementView(startAction: action)
        case .data:
            DataManagementView()
        case .language:
            LanguageSettingsView()
        case .currency:
            CurrencySettingsView()
        case .appearance:
            AppearanceSettingsView()
        case .security:
            AppLockSettingsView()
        case .help:
            HelpCenterView()
        case .about:
            AboutView()
        case .bills(let route):
            BillsRouteDestinationView(route: route)
        }
    }

    private func loadCounts(force: Bool = false) async {
        let requestedVersion = app.dataVersion
        if !force, let cached = app.cachedManageOverview() {
            loadedSnapshot = cached
            loadedVersion = requestedVersion
            return
        }
        do {
            let snapshot = try await app.analytics.fetchManageCountsAsync()
            guard !Task.isCancelled, app.dataVersion == requestedVersion else { return }
            app.storeManageOverview(snapshot, forVersion: requestedVersion)
            loadedSnapshot = snapshot
            loadedVersion = requestedVersion
        } catch {
            guard !Task.isCancelled else { return }
            // Counts are optional. Pull to refresh retries without blocking navigation.
        }
    }
}

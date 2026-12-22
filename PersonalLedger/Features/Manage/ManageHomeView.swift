import SwiftUI

enum ManageRoute: Hashable {
    case favorites
    case merchants
    case categories
    case tags
    case data
    case language
    case currency
    case security
    case appearance
    case help
    case about
    case financialReview(FinancialReviewEntry)
    case reviewBills(FinancialReviewBillsContext)
    case bills(BillsRoute)
}

struct ManageHomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @State private var categoryCount = 0
    @State private var tagCount = 0
    @State private var merchantCount = 0
    @State private var transactionCount = 0
    @State private var totalIncomeMinor: Int64 = 0
    @State private var totalExpenseMinor: Int64 = 0
    @State private var metricSelection: [ManageMetric] = ManageMetric.defaultSelection
    @State private var showMetricEditor = false
    @State private var showProUpgrade = false
    @State private var metricRoute: ManageRoute?

    var body: some View {
        List {
            Section {
                Group {
                    if metricSelection.isEmpty {
                        Button {
                            openMetricEditor()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                Text("选择要显示的统计指标")
                                Spacer()
                            }
                            .foregroundStyle(Color.accentColor)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("manage.metric.emptyAdd")
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Array(metricSelection.enumerated()), id: \.element) { index, metric in
                                if index > 0 {
                                    Divider().frame(height: 32)
                                }
                                metricButton(metric)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                .listRowBackground(Color(uiColor: .secondarySystemBackground))
            } header: {
                HStack {
                    Text("概览")
                    Spacer()
                    Button("自定义") { openMetricEditor() }
                        .font(.caption.weight(.medium))
                        .accessibilityIdentifier("manage.metrics.customize")
                }
            }

            Section("记账与分类") {
                NavigationLink(value: ManageRoute.favorites) {
                    ManageMenuRow(icon: "heart.fill", color: .ledgerExpense,
                                  title: "常用分类",
                                  subtitle: "支出、收入各一套；每类最多 5 个，可自定义排序")
                }
                .accessibilityIdentifier("manage.favorites")
                NavigationLink(value: ManageRoute.merchants) {
                    ManageMenuRow(icon: "storefront.fill", color: .blue,
                                  title: "常用商户",
                                  subtitle: "商户 / 对象快捷填写选项，可增删与排序")
                }
                .accessibilityIdentifier("manage.merchants")
                NavigationLink(value: ManageRoute.categories) {
                    ManageMenuRow(icon: "square.grid.2x2.fill", color: .ledgerIncome,
                                  title: "分类管理",
                                  subtitle: "一级/二级分类、名称、图标、颜色、启停与排序")
                }
                .accessibilityIdentifier("manage.categories")
                NavigationLink(value: ManageRoute.tags) {
                    ManageMenuRow(icon: "tag.fill", color: .ledgerExpense,
                                  title: "标签管理",
                                  subtitle: "跨分类标记生活场景")
                }
                .accessibilityIdentifier("manage.tags")
            }

            Section {
                NavigationLink(value: ManageRoute.data) {
                    ManageMenuRow(icon: "externaldrive.fill", color: .blue,
                                  title: "数据管理",
                                  subtitle: "完整 JSON 备份与恢复、账本概况与隐私说明")
                }
                .accessibilityIdentifier("manage.data")
            } header: {
                Text("数据与隐私")
            } footer: {
                Text("所有账单与设置仅保存在这台设备，无云端同步；可手动导出 JSON，也可启用自动备份。")
            }

            Section("回顾") {
                NavigationLink(value: ManageRoute.financialReview(.manage)) {
                    ManageMenuRow(icon: "book.closed.fill", color: .teal,
                                  title: "月度回顾",
                                  subtitle: "查看最近完整月份的收支与变化")
                }
                .accessibilityIdentifier("manage.financialReview")
            }

            Section("应用设置") {
                NavigationLink(value: ManageRoute.currency) {
                    ManageMenuRow(icon: "banknote.fill", color: .green,
                                  title: "货币与汇率",
                                  subtitle: "基准货币、交易货币与手动汇率快照")
                }
                .accessibilityIdentifier("manage.currency")
                NavigationLink(value: ManageRoute.language) {
                    ManageMenuRow(icon: "globe", color: .teal,
                                  title: "语言",
                                  subtitle: "应用界面语言；可跟随系统、简体中文、繁體中文或 English")
                }
                .accessibilityIdentifier("manage.language")
                NavigationLink(value: ManageRoute.appearance) {
                    ManageMenuRow(icon: "circle.lefthalf.filled", color: .purple,
                                  title: "外观与偏好",
                                  subtitle: "外观跟随系统，也可手动选择浅色或深色")
                }
                .accessibilityIdentifier("manage.appearance")
                NavigationLink(value: ManageRoute.security) {
                    ManageMenuRow(icon: "lock.shield.fill", color: .indigo,
                                  title: "应用锁",
                                  subtitle: "打开 App 时使用面容 ID、触控 ID 或 iPhone 密码")
                }
                .accessibilityIdentifier("manage.security")
                NavigationLink(value: ManageRoute.about) {
                    ManageMenuRow(icon: "info.circle.fill", color: .brown,
                                  title: "关于账页",
                                  subtitle: "版本信息、隐私政策、开源许可与本地数据说明")
                }
                .accessibilityIdentifier("manage.about")
            }

            Section("帮助与支持") {
                NavigationLink(value: ManageRoute.help) {
                    ManageMenuRow(icon: "questionmark.circle.fill", color: .indigo,
                                  title: "帮助与反馈",
                                  subtitle: "离线帮助、反馈模板与 GitHub 入口")
                }
                .accessibilityIdentifier("manage.help")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(for: ManageRoute.self) { route in
            destination(for: route)
        }
        .navigationDestination(item: $metricRoute) { route in
            destination(for: route)
        }
        .sheet(isPresented: $showMetricEditor) {
            NavigationStack { ManageMetricsEditor() }
        }
        .navigationDestination(isPresented: $showProUpgrade) {
            ProUpgradeView()
        }
        .task(id: app.dataVersion) { await loadCounts() }
    }

    private func metricButton(_ metric: ManageMetric) -> some View {
        Button {
            open(metric)
        } label: {
            manageMetric(metric.title, valueText(for: metric))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(metric.title)，\(valueText(for: metric))，查看")
        .accessibilityIdentifier("manage.metric.\(metric.rawValue)")
    }

    private func open(_ metric: ManageMetric) {
        switch metric {
        case .transactions:
            router.openBillsRoot()
        case .categories:
            metricRoute = .categories
        case .tags:
            metricRoute = .tags
        case .merchants:
            metricRoute = .merchants
        case .income:
            openAllTimeSearch(type: .income)
        case .expense:
            openAllTimeSearch(type: .expense)
        case .net:
            openAllTimeSearch(type: nil)
        }
    }

    private func openAllTimeSearch(type: TransactionType?) {
        var filter = SearchFilter(type: type)
        if let bounds = try? app.transactions.dateRange() {
            filter.startDate = bounds.first
            filter.endDate = bounds.last
        }
        router.openSearch(filter)
    }

    private func valueText(for metric: ManageMetric) -> String {
        switch metric {
        case .transactions: return "\(transactionCount)"
        case .categories: return "\(categoryCount)"
        case .tags: return "\(tagCount)"
        case .merchants: return "\(merchantCount)"
        case .income: return Money.plain(totalIncomeMinor, type: .income)
        case .expense: return Money.plain(totalExpenseMinor, type: .expense)
        case .net:
            let net = totalIncomeMinor - totalExpenseMinor
            return Money.plain(net)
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
        case .financialReview(let entry):
            FinancialReviewView(entry: entry, clock: app.reviewClock)
        case .reviewBills(let context):
            FinancialReviewBillsView(context: context)
        case .bills(let route):
            BillsRouteDestinationView(route: route)
        }
    }

    private func openMetricEditor() {
        if app.canUse(.headlineMetrics) {
            showMetricEditor = true
        } else {
            showProUpgrade = true
        }
    }

    private func manageMetric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(L10n.localized(title))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func loadCounts() async {
        let requestedVersion = app.dataVersion
        let categories = try? await app.categories.countAsync()
        let tags = try? await app.tags.countAsync()
        let merchants = try? await app.merchants.countAsync()
        let transactions = try? await app.transactions.totalCountAsync()
        let selection = ManageMetric.decode(app.appSettings.metricsConfig)
        var totals: AnalyticsTotals?
        if let bounds = try? await app.transactions.dateRangeAsync() {
            let period = AnalyticsPeriod.make(kind: .all, anchor: .today(),
                                              customStart: bounds.first, customEnd: bounds.last)
            totals = try? await app.analytics.totalsAsync(for: period)
        }
        guard !Task.isCancelled, app.dataVersion == requestedVersion else { return }
        if let categories { categoryCount = categories }
        if let tags { tagCount = tags }
        if let merchants { merchantCount = merchants }
        if let transactions { transactionCount = transactions }
        metricSelection = selection
        totalIncomeMinor = totals?.incomeMinor ?? 0
        totalExpenseMinor = totals?.expenseMinor ?? 0
    }
}

private struct ManageMenuRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.localized(title))
                    .font(.body)
                Text(L10n.localized(subtitle))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

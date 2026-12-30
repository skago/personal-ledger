import SwiftUI

/// Root of the central "+" tab. The entire flow is a single independent page:
/// choose a type, drill into an actual leaf category, then amount/calculator.
struct EntryFlowView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var type: TransactionType = .expense
    @State private var categories: [CategoryRecord] = []
    @State private var categoryUsageStats: [String: CategoryUsageStats] = [:]
    @State private var favorites: [CategoryRecord] = []
    @State private var selectedRoot: CategoryRecord?
    @State private var selectedCategory: CategoryRecord?
    @State private var showCategoryPicker = false
    @State private var categorySearchQuery = ""
    @State private var categoryBrowseSort: CategoryBrowseSort = .byUsage
    @AppStorage(EntryCurrencyPreference.key) private var showCurrencyField = false

    @State private var amountText = ""
    @State private var note = ""
    @State private var dateString = DateOnly.today().string
    @State private var currencyCode = ""
    @State private var exchangeRateText = ""
    @State private var tagIds: Set<String> = []
    @State private var merchant = ""
    @State private var allTags: [TagRecord] = []

    @State private var errorMessage: String?
    @State private var loading = true
    @State private var loadError: String?
    @State private var isSaving = false
    @State private var justEvaluated = false
    @State private var activeSheet: EntrySheet?
    @State private var showCategorySettings = false
    @State private var editingFavorites = false
    @State private var showPickerSettings = false
    @State private var didApplyPrefill = false
    @FocusState private var noteFocused: Bool

    private enum EntrySheet: String, Identifiable {
        case date, tags, merchant, currency
        var id: String { rawValue }
    }

    private enum CategoryBrowseSort: String, CaseIterable, Identifiable {
        case byUsage
        case byOrder

        var id: String { rawValue }

        var title: String {
            switch self {
            case .byUsage: L10n.localized("按常用")
            case .byOrder: L10n.localized("按默认顺序")
            }
        }
    }

    private var baseCurrency: String {
        CurrencyCatalog.normalizedCode(app.appSettings.currency)
    }

    private var activeCurrency: String {
        currencyCode.isEmpty ? baseCurrency : currencyCode
    }

    @State private var allCategoryById: [String: CategoryRecord] = [:]
    @State private var duplicatesByType: [TransactionType: Set<String>] = [:]

    private var roots: [CategoryRecord] {
        let base = categories.filter { $0.type == type && $0.parentId == nil && $0.isActive && !$0.isSystem }
        return sortedForBrowse(base)
    }

    private var currentFavorites: [CategoryRecord] {
        favorites.filter { $0.type == type }
    }

    private var presentedCategories: [CategoryRecord] {
        guard let selectedRoot else { return roots }
        return sortedForBrowse(activeChildren(of: selectedRoot))
    }

    private var selectableLeafSearchResults: [CategoryRecord] {
        let trimmed = categorySearchQuery.trimmed
        guard !trimmed.isEmpty else { return [] }
        let byId = allCategoryById
        let leaves = CategoryRepository.orderedSelectableLeaves(categories)
            .filter { $0.type == type && !$0.isSystem }
            .filter { CategoryRepository.matchesQuery(trimmed, category: $0, byId: byId) }
        return leaves.sorted { lhs, rhs in
            let leftCount = categoryUsageStats[lhs.id]?.transactionCount ?? 0
            let rightCount = categoryUsageStats[rhs.id]?.transactionCount ?? 0
            if leftCount != rightCount { return leftCount > rightCount }
            let leftLast = categoryUsageStats[lhs.id]?.lastUsedDate ?? ""
            let rightLast = categoryUsageStats[rhs.id]?.lastUsedDate ?? ""
            if leftLast != rightLast { return leftLast > rightLast }
            return (lhs.sortOrder, lhs.displayName) < (rhs.sortOrder, rhs.displayName)
        }
    }

    private func sortedForBrowse(_ items: [CategoryRecord]) -> [CategoryRecord] {
        items.sorted { lhs, rhs in
            if categoryBrowseSort == .byUsage {
                let leftCount = CategoryRepository.effectiveUsageCount(
                    for: lhs, in: categories, stats: categoryUsageStats
                )
                let rightCount = CategoryRepository.effectiveUsageCount(
                    for: rhs, in: categories, stats: categoryUsageStats
                )
                if leftCount != rightCount { return leftCount > rightCount }
                let leftLast = categoryUsageStats[lhs.id]?.lastUsedDate ?? ""
                let rightLast = categoryUsageStats[rhs.id]?.lastUsedDate ?? ""
                if leftLast != rightLast { return leftLast > rightLast }
            }
            return (lhs.sortOrder, lhs.displayName) < (rhs.sortOrder, rhs.displayName)
        }
    }

    private func disambiguatedChipTitle(for category: CategoryRecord) -> String {
        let key = category.displayName.trimmed.lowercased()
        guard duplicatesByType[type]?.contains(key) == true else { return category.displayName }
        if let parentId = category.parentId, let parent = allCategoryById[parentId] {
            return "\(parent.displayName) / \(category.displayName)"
        }
        return L10n.localized("\(category.displayName) · 一级")
    }

    private var isEnteringExpression: Bool {
        amountText.contains("+") || amountText.contains("-")
    }

    private var amountValueText: String {
        let digits = CurrencyCatalog.fractionDigits(for: activeCurrency)
        return amountText.isEmpty ? Money.decimalString(0, fractionDigits: digits) : amountText
    }

    private var dateKeyTitle: String {
        guard let date = DateOnly(string: dateString) else { return "今天" }
        return date == .today() ? "今天" : DateDisplay.shortDay(date)
    }

    private var categoryPath: String {
        guard let selectedCategory else { return "" }
        if let parentId = selectedCategory.parentId, let parent = allCategoryById[parentId] {
            return "\(parent.displayName) / \(selectedCategory.displayName)"
        }
        return selectedCategory.displayName
    }

    var body: some View {
        NavigationStack {
            mainContent
        }
    }

    private var mainContent: some View {
        Group {
            if let loadError, categories.isEmpty, !loading {
                ErrorStateView(message: loadError) { Task { await loadReferences() } }
            } else {
                content
            }
        }
        .background(Color.ledgerCanvas.ignoresSafeArea())
        .task(id: app.dataVersion) { await loadReferences() }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
        .sheet(isPresented: $showCategoryPicker) {
            categoryPickerSheet
        }
        .navigationDestination(isPresented: $showCategorySettings) {
            CategoryListView()
        }
        .onAppear {
            if showCurrencyField || activeCurrency != baseCurrency { moreOptions = true }
        }
        .onChange(of: showCurrencyField) { _, visible in
            guard !visible else { moreOptions = true; return }
            noteFocused = false
            currencyCode = baseCurrency
            exchangeRateText = ""
        }
        .toolbar(.hidden, for: .navigationBar)
        .ledgerKeyboardDone(noteFocused, id: "quickEntry.noteDone") {
            noteFocused = false
        }
    }

    @State private var moreOptions = false
    @State private var editingNote = false

    private var content: some View {
        VStack(spacing: 0) {
            topBar.padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {

                    entryAmount
                    shortcuts
                    Divider()
                    HStack {
                        Button {
                            noteFocused = false
                            activeSheet = .date
                        } label: {
                            Label(L10n.localized(dateKeyTitle), systemImage: "calendar")
                                .frame(minHeight: 44)
                        }.accessibilityIdentifier("quickEntry.key.date")
                        Spacer()
                        Button {
                            noteFocused = false
                            moreOptions.toggle()
                        } label: {
                            HStack {
                                Text("更多选项")
                                Image(systemName: moreOptions ? "chevron.up" : "chevron.down").font(.caption)
                            }.frame(minHeight: 44)
                        }.accessibilityIdentifier("quickEntry.more")
                    }.buttonStyle(.plain)
                    if moreOptions {
                        secondaryTools
                        if editingNote || !note.isEmpty { noteField }
                        if activeCurrency != baseCurrency { dockExchangeRateRow }
                    }
                    if dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact {
                        keypad
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 10)
            }.scrollDismissesKeyboard(.interactively)
            .frame(maxHeight: dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact || noteFocused ? .infinity : (moreOptions ? 304 : 236))
            if !dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact && !noteFocused {
                keypad.padding(.horizontal, 14).padding(.bottom, 12)
                Spacer(minLength: 0)
            }
        }
        .accessibilityHidden(showCategoryPicker)
    }

    private var shortcuts: some View {
        let quick = currentFavorites.prefix(4)
        return HStack(alignment: .top, spacing: 4) {
            ForEach(quick) { category in
                Button { chooseCategory(category) } label: {
                    VStack(spacing: 4) {
                        CategoryIcon(category: category, size: 30)
                        Text(disambiguatedChipTitle(for: category)).font(.caption)
                            .lineLimit(2).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(selectedCategory?.id == category.id ? Color.ledgerSageSoft : .clear,
                                in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityIdentifier("quickEntry.favorite.\(category.id)")
            }
            Button {
                noteFocused = false
                selectedRoot = nil
                showCategoryPicker = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2").frame(height: 30)
                    Text("全部").font(.caption)
                }.frame(maxWidth: .infinity, minHeight: 58)
            }.accessibilityIdentifier("quickEntry.all")
        }.buttonStyle(.plain)
    }

    private var entryAmount: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Row 1: Selected category pill + right-aligned crisp amount right above keypad
            HStack(alignment: .center, spacing: 10) {
                dockCategoryPill
                Spacer(minLength: 6)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(activeCurrency == "CNY" ? "¥" : activeCurrency)
                        .font(.headline).foregroundStyle(.secondary)
                    Text(amountValueText)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(errorMessage == nil ? Color.primary : Color.red)
                        .accessibilityLabel("金额 \(amountText.isEmpty ? "0" : amountText)")
                        .accessibilityIdentifier("quickEntry.amount")
                    if !amountText.isEmpty {
                        Button {
                            clearAmount()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.tertiary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清空")
                        .accessibilityIdentifier("quickEntry.key.clear")
                    }
                }
            }

            if let errorMessage {
                Text(L10n.localized(errorMessage))
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("quickEntry.error")
            } else if isEnteringExpression {
                Text("支持 + − 算式；点右下角「=」结算")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

        }
        .padding(.vertical, 6)
    }

    private var dockCategoryPill: some View {
        Button {
            noteFocused = false
            selectedRoot = selectedCategory?.parentId.flatMap { allCategoryById[$0] }
            showCategoryPicker = true
        } label: {
            HStack(spacing: 7) {
                if let selectedCategory {
                    CategoryIcon(category: selectedCategory, size: 28)
                } else {
                    LedgerIconBadge(systemImage: "tray.fill", tint: .ledgerInk,
                                    softTint: .ledgerFill, size: 28, iconSize: 12, cornerRadius: 8)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.localized(selectedCategory == nil ? "待分类" : categoryPath))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if selectedCategory == nil {
                        Text("未选自动待分类")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.trailing, 8)
            .padding(.leading, 4)
            .padding(.vertical, 4)
            .background(Color.ledgerFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selectedCategory == nil
                            ? L10n.localized("选择分类；未选择时自动记入「待分类」")
                            : L10n.localized("当前分类 \(categoryPath)，点按更换分类"))
        .accessibilityIdentifier("quickEntry.category")
    }

    private var dockExchangeRateRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(L10n.localized("1 \(activeCurrency) ="))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                TextField("0", text: $exchangeRateText)
                    .font(.caption.monospacedDigit())
                    .keyboardType(.decimalPad)
                    .focused($noteFocused)
                    .frame(width: 82)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("quickEntry.rate")
                Text(baseCurrency)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            if exchangeRateText.trimmed.isEmpty {
                Text("未设置汇率：将按未换算保存，不计入基准货币合计。")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("quickEntry.rateMissing")
            }
        }
    }

    private var topBar: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Keep the type choices on their own full-width row so long
                // English labels and scaled Chinese labels never turn into "…".
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        entryBackButton
                        Spacer()
                        searchToggleButton
                    }
                    typeSwitch
                }
            } else {
                ZStack {
                    typeSwitch
                    HStack {
                        entryBackButton
                        Spacer()
                        searchToggleButton
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private var entryBackButton: some View {
        Button {
            noteFocused = false
            router.cancelNewEntry()
        } label: {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .background(Color.ledgerFill, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
        .accessibilityIdentifier("quickEntry.back")
    }

    private var searchToggleButton: some View {
        Button {
            noteFocused = false
            selectedRoot = nil
            showCategoryPicker = true
        } label: {
            Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
        }
        .accessibilityLabel("搜索分类")
        .accessibilityIdentifier("quickEntry.searchToggle")
    }

    private var typeSwitch: some View {
        HStack(spacing: 2) {
            ForEach(TransactionType.allCases) { option in
                let selected = option == type
                Button {
                    changeType(option)
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.62 : 1)
                        .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 0 : 65,
                               maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 65,
                               minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : 34,
                               maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : 34)
                        .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("quickEntry.type.\(option.rawValue)")
            }
        }
        .padding(3)
        .background(Color.ledgerFill, in: Capsule())
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
    }

    // MARK: - Category chooser

    private var categoryChooser: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !categorySearchQuery.trimmed.isEmpty {
                categorySearchResultsSection
            } else {
                if let selectedRoot {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { self.selectedRoot = nil }
                        } label: {
                            Label("全部一级分类", systemImage: "chevron.left")
                                .font(.subheadline.weight(.medium))
                                .frame(minHeight: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("quickEntry.categoryBack")
                        Spacer()
                        Text(selectedRoot.displayName)
                            .font(.headline)
                    }
                    Text(L10n.localized("选择「\(selectedRoot.displayName)」下的二级分类"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    categoryBrowseSortBar
                }

                LazyVGrid(columns: categoryGridColumns, spacing: 12) {
                    ForEach(presentedCategories) { category in
                        categoryCell(category)
                    }
                    if selectedRoot == nil {
                        categorySettingsCell
                    }
                }

                if presentedCategories.isEmpty {
                    Text(selectedRoot == nil ? "还没有可用的\(type.title)分类。" : "这个一级分类下还没有可用的二级分类。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                }
            }
        }
    }

    private var categoryBrowseSortBar: some View {
        HStack(spacing: 8) {
            Text("排序")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 2) {
                ForEach(CategoryBrowseSort.allCases) { option in
                    let selected = categoryBrowseSort == option
                    Button {
                        categoryBrowseSort = option
                    } label: {
                        Text(option.title)
                            .font(.caption.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(selected ? Color.accentColor.opacity(0.13) : Color.clear,
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                    .accessibilityIdentifier("quickEntry.categorySort.\(option.rawValue)")
                }
            }
            .padding(3)
            .background(Color.ledgerFill, in: Capsule())
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var categorySearchResultsSection: some View {
        let results = selectableLeafSearchResults
        if results.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "没有找到匹配的分类",
                message: "试试其他关键词，例如“餐饮”或“食品酒水 餐饮”。"
            )
            .padding(.top, 20)
        } else {
            VStack(spacing: 0) {
                ForEach(results) { category in
                    categorySearchResultRow(category)
                    if category.id != results.last?.id {
                        Divider().padding(.leading, 54)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color.ledgerCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func categorySearchResultRow(_ category: CategoryRecord) -> some View {
        let byId = allCategoryById
        let usageCount = categoryUsageStats[category.id]?.transactionCount ?? 0
        let parentName = category.parentId.flatMap { byId[$0]?.displayName }
        let levelText = parentName ?? L10n.localized("一级分类")
        let detailSubtitle = usageCount > 0
            ? L10n.localized("\(levelText) · \(usageCount) 笔")
            : levelText
        let isSelected = selectedCategory?.id == category.id
        return Button {
            chooseCategory(category)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: category, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(category.displayName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if hasBuiltInCategoriesOfCurrentType {
                            Text(L10n.localized(category.isBuiltInCategory ? "预置" : "自定义"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(category.isBuiltInCategory ? Color.secondary : Color.accentColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    category.isBuiltInCategory ? Color.ledgerFill : Color.accentColor.opacity(0.12),
                                    in: Capsule()
                                )
                        }
                    }
                    Text(detailSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(CategoryRepository.fullPath(of: category, byId: byId))，\(detailSubtitle)")
        .accessibilityIdentifier("quickEntry.categorySearch.row.\(category.id)")
    }

    private var categoryGridColumns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

    private var categoryPickerSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if categorySearchQuery.trimmed.isEmpty && selectedRoot == nil {
                        favoritesSection
                    }
                    categoryChooser
                }.padding(.horizontal, 16).padding(.vertical, 12)
            }
            .background(Color.ledgerCanvas.ignoresSafeArea())
            .navigationTitle("选择分类")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $categorySearchQuery,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "搜索分类名称或路径")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        noteFocused = false
                        categorySearchQuery = ""
                        showCategoryPicker = false
                    }
                    .accessibilityIdentifier("quickEntry.category.close")
                }
            }
            .navigationDestination(isPresented: $editingFavorites) {
                FavoriteCategoriesEditorView(initialType: type)
            }
            .navigationDestination(isPresented: $showPickerSettings) {
                CategoryListView()
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onDisappear {
            categorySearchQuery = ""
        }
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("常用分类")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("编辑") { editingFavorites = true }
                    .font(.caption.weight(.medium))
                    .accessibilityIdentifier("categorySelect.editFavorites")
            }
            quickCategoryList(currentFavorites)
        }
    }

    @ViewBuilder
    private func quickCategoryList(_ items: [CategoryRecord]) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // A horizontal chip strip hides most of its content at very large
            // text sizes. Give every shortcut a readable full-width row so it
            // is visible and reachable without a tiny sideways gesture.
            VStack(alignment: .leading, spacing: 8) {
                ForEach(items) { category in
                    quickCategoryButton(category)
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { category in
                        quickCategoryButton(category)
                    }
                }
            }
        }
    }

    private func quickCategoryButton(_ category: CategoryRecord) -> some View {
        let chipTitle = disambiguatedChipTitle(for: category)
        return Button {
            chooseCategory(category)
        } label: {
            HStack(spacing: 5) {
                if let filename = category.customIcon,
                   let image = app.categoryIcons.image(named: filename) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 18, height: 18)
                        .clipShape(Circle())
                } else {
                    Image(systemName: LedgerSymbols.validName(category.icon, fallback: "tag.fill"))
                        .font(.caption.weight(.semibold))
                }
                Text(chipTitle)
                    .font(.caption.weight(.medium))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(Color(hex: category.color))
            .padding(.horizontal, 9)
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : 30)
            .background(Color(hex: category.color).opacity(0.12), in: Capsule())
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil,
                   alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(L10n.localized("常用分类")) \(chipTitle)")
        .accessibilityIdentifier("quickEntry.favorite.\(category.id)")
    }

    private var hasBuiltInCategoriesOfCurrentType: Bool {
        categories.contains { $0.type == type && !$0.isSystem && $0.isBuiltInCategory }
    }

    private var categorySettingsCell: some View {
        Button {
            noteFocused = false
            if showCategoryPicker {
                showPickerSettings = true
            } else {
                showCategorySettings = true
            }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.ledgerFill)
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.ledgerBorder, lineWidth: 0.75)
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 46, height: 46)
                Text("分类设置")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("分类设置，管理新增编辑删除排序与图标")
        .accessibilityIdentifier("quickEntry.categorySettings")
    }

    private func categoryCell(_ category: CategoryRecord) -> some View {
        let children = children(of: category)
        let isSelected = selectedCategory?.id == category.id
        let tint = Color(hex: category.color)
        return Button {
            if children.isEmpty {
                chooseCategory(category)
            } else {
                withAnimation(.easeInOut(duration: 0.16)) { selectedRoot = category }
            }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(isSelected ? Color.accentColor : tint.opacity(0.15))
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(isSelected ? Color.accentColor : tint.opacity(0.24), lineWidth: 0.6)
                    if let filename = category.customIcon, let image = app.categoryIcons.image(named: filename) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    } else {
                        Image(systemName: LedgerSymbols.validName(category.icon, fallback: "tag.fill"))
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(isSelected ? Color.white : tint)
                    }
                }
                .frame(width: 46, height: 46)
                VStack(spacing: 1) {
                    HStack(spacing: 2) {
                        Text(category.displayName)
                            .font(.caption)
                            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                            .lineLimit(1)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.75)
                        if !children.isEmpty {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    let usageCount = CategoryRepository.effectiveUsageCount(
                        for: category, in: categories, stats: categoryUsageStats
                    )
                    if usageCount > 0 {
                        Text(L10n.localized("\(usageCount) 笔"))
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(categoryAccessibilityLabel(category, children: children, isSelected: isSelected))
        .accessibilityIdentifier("quickEntry.category.\(category.id)")
    }

    private func categoryAccessibilityLabel(_ category: CategoryRecord,
                                             children: [CategoryRecord],
                                             isSelected: Bool) -> String {
        let kind = L10n.localized(category.isBuiltInCategory ? "预置分类" : "自定义分类")
        let state = children.isEmpty
            ? L10n.localized(isSelected ? "已选" : "可直接选择")
            : L10n.localized("\(children.count) 个二级分类")
        return "\(category.displayName)，\(kind)，\(state)"
    }

    private func children(of root: CategoryRecord) -> [CategoryRecord] {
        categories.filter { $0.parentId == root.id }
            .sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    private func activeChildren(of root: CategoryRecord) -> [CategoryRecord] {
        children(of: root).filter { $0.isActive && !$0.isSystem }
    }

    private func chooseCategory(_ category: CategoryRecord) {
        selectedCategory = category
        selectedRoot = nil
        categorySearchQuery = ""
        showCategoryPicker = false
        errorMessage = nil
        noteFocused = false
    }

    private func changeType(_ newType: TransactionType) {
        guard newType != type else { return }
        type = newType
        selectedCategory = nil
        selectedRoot = nil
        categorySearchQuery = ""
        showCategoryPicker = false
        errorMessage = nil
        noteFocused = false
        justEvaluated = false
        // Favorites for both expense and income are preloaded together
        // in loadReferences(), so toggling direction never blocks on SQLite.
        // Amount, date, note, tags and merchant deliberately stay in the form.
    }

    // MARK: - Amount editor

    private func selectCurrency(_ code: String) {
        noteFocused = false
        let normalized = CurrencyCatalog.normalizedCode(code)
        currencyCode = normalized
        if normalized == baseCurrency {
            exchangeRateText = ""
        } else if let record = try? app.exchangeRates.fetch(baseCurrency: baseCurrency, currency: normalized) {
            exchangeRateText = record.rate
        } else {
            exchangeRateText = ""
        }
        errorMessage = nil
    }

    private var noteField: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.alignleft")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("添加备注（可选）", text: $note)
                .font(.subheadline)
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
                .accessibilityIdentifier("quickEntry.note")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 38)
        .background(Color.ledgerFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var secondaryTools: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: dynamicTypeSize.isAccessibilitySize ? 2 : 4)) {
            secondaryButton(title: "备注", icon: "pencil", id: "quickEntry.shortcut.note", selected: !note.isEmpty) {
                editingNote = true
                Task { @MainActor in
                    await Task.yield()
                    noteFocused = true
                }
            }
            secondaryButton(title: "商户", icon: "storefront", id: "quickEntry.shortcut.merchant", selected: !merchant.isEmpty) {
                activeSheet = .merchant
            }.accessibilityValue(merchant)
            secondaryButton(title: "标签", icon: "tag", id: "quickEntry.shortcut.tags", selected: !tagIds.isEmpty) {
                activeSheet = .tags
            }.accessibilityValue(String(tagIds.count))
            secondaryButton(title: !showCurrencyField && activeCurrency == baseCurrency ? "币种" : activeCurrency,
                            icon: "banknote", id: "quickEntry.currency", selected: activeCurrency != baseCurrency) {
                activeSheet = .currency
            }
        }
    }

    private func secondaryButton(title: String, icon: String, id: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            noteFocused = false
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: LedgerSymbols.validName(icon, fallback: "tag"))
                Text(L10n.localized(title)).font(.footnote.weight(.medium))
            }
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    // MARK: - Custom calculator keypad

    private var keypad: some View {
        VStack(spacing: 5) {
            keypadRow(keys: [.digit("1"), .digit("2"), .digit("3"), .operator("+")])
            keypadRow(keys: [.digit("4"), .digit("5"), .digit("6"), .operator("-")])
            if dynamicTypeSize.isAccessibilitySize {
                keypadRow(keys: [.digit("7"), .digit("8"), .digit("9")])
                keypadRow(keys: [.digit("."), .digit("0")])
                keypadRow(keys: [.delete, .submit])
            } else {
                keypadRow(keys: [.digit("7"), .digit("8"), .digit("9"), .delete])
                keypadRow(keys: [.digit("."), .digit("0"), .equals, .submit])
            }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .contain)
    }

    private enum Key: Hashable {
        case digit(String)
        case `operator`(String)
        case equals
        case delete
        case submit
    }

    private func keypadRow(keys: [Key]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                keypadButton(key)
            }
        }
    }

    @ViewBuilder
    private func keypadButton(_ key: Key) -> some View {
        switch key {
        case .digit(let digit):
            keycap(title: digit, id: digit == "." ? "quickEntry.key.dot" : "quickEntry.key.\(digit)") {
                appendNumeric(digit)
            }
        case .operator(let op):
            keycap(title: op, id: "quickEntry.key.\(op)", foreground: .secondary) {
                appendOperator(op)
            }
        case .equals:
            keycap(title: "=", id: "quickEntry.key.equals") { submit() }
                .disabled(!isEnteringExpression)
                .opacity(isEnteringExpression ? 1 : 0.55)
        case .delete:
            keycap(title: "删除", id: "quickEntry.key.delete", font: .subheadline.weight(.medium),
                   foreground: .secondary) {
                deleteLast()
            }
        case .submit:
            keycap(
                title: isEnteringExpression && dynamicTypeSize.isAccessibilitySize ? "=" : "完成",
                id: isEnteringExpression && dynamicTypeSize.isAccessibilitySize ? "quickEntry.key.equals" : "quickEntry.key.done",
                font: .headline.weight(.semibold), foreground: .white, background: Color.accentColor
            ) {
                if isEnteringExpression && !dynamicTypeSize.isAccessibilitySize {
                    submit()
                    guard justEvaluated, errorMessage == nil else { return }
                }
                submit()
            }
        }
    }

    private func keycap(title: String, id: String, font: Font = .title2.weight(.semibold),
                        foreground: Color = .primary, background: Color = Color.ledgerFill,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L10n.localized(title))
                .font(font)
                .lineLimit(1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.42 : 0.8)
                .padding(.horizontal, 2)
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity,
                       minHeight: dynamicTypeSize.isAccessibilitySize ? 60 : 48)
                .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func appendNumeric(_ key: String) {
        noteFocused = false
        errorMessage = nil
        if key == "." {
            appendDecimalPoint()
        } else {
            appendDigits(key)
        }
    }

    private func appendDigits(_ key: String) {
        if justEvaluated {
            amountText = ""
            justEvaluated = false
        }
        guard amountText.count + key.count <= 24 else { return }
        if isEnteringExpression {
            let segment = amountText.split(whereSeparator: { $0 == "+" || $0 == "-" }).last.map(String.init) ?? ""
            if segment == "0", key != "00" { amountText.removeLast(); amountText.append(key) }
            else { amountText.append(key) }
            return
        }
        if amountText == "0" { amountText = key == "00" ? "0" : key; return }
        amountText.append(key)
    }

    private func appendDecimalPoint() {
        guard CurrencyCatalog.fractionDigits(for: activeCurrency) > 0 else { return }
        if justEvaluated {
            amountText = ""
            justEvaluated = false
        }
        if isEnteringExpression {
            let segment = amountText.split(whereSeparator: { $0 == "+" || $0 == "-" }).last.map(String.init) ?? ""
            guard !segment.contains(".") else { return }
            amountText.append(segment.isEmpty ? "0." : ".")
            return
        }
        guard !amountText.contains(".") else { return }
        amountText = amountText.isEmpty ? "0." : amountText + "."
    }

    private func appendOperator(_ op: String) {
        noteFocused = false
        errorMessage = nil
        justEvaluated = false
        guard !amountText.isEmpty else { return }
        if let last = amountText.last, last == "+" || last == "-" {
            amountText.removeLast()
            amountText.append(op)
            return
        }
        if amountText.hasSuffix(".") { amountText.removeLast() }
        amountText.append(op)
    }

    private func deleteLast() {
        errorMessage = nil
        justEvaluated = false
        guard !amountText.isEmpty else { return }
        amountText.removeLast()
    }

    private func clearAmount() {
        errorMessage = nil
        justEvaluated = false
        amountText = ""
    }

    private func submit() {
        guard !isSaving else { return }
        noteFocused = false
        errorMessage = nil
        if isEnteringExpression {
            let expressionDigits = CurrencyCatalog.fractionDigits(for: activeCurrency)
            guard let result = CalculatorEngine.minorUnits(from: amountText, fractionDigits: expressionDigits) else {
                errorMessage = "算式无效，或结果必须大于零且不超过金额上限。"
                return
            }
            amountText = Money.decimalString(result, fractionDigits: expressionDigits)
            justEvaluated = true
            return
        }
        // Category is optional in the quick-entry flow. The repository maps a
        // nil category to the matching system 「待分类」 so an amount can be
        // recorded without first hunting for a category.
        let categoryId = selectedCategory?.type == type ? selectedCategory?.id : nil
        let digits = CurrencyCatalog.fractionDigits(for: activeCurrency)
        guard let amount = Money.parse(amountText, fractionDigits: digits), amount > 0 else {
            errorMessage = amountText.trimmed.isEmpty ? "请输入金额。" : "请输入有效金额。"
            return
        }
        guard DateOnly(string: dateString) != nil else {
            errorMessage = "请选择有效的日期。"
            return
        }
        let trimmedRate = exchangeRateText.trimmed
        var normalizedRate: String?
        if activeCurrency != baseCurrency && !trimmedRate.isEmpty {
            guard let canonical = CurrencyMath.canonicalRate(trimmedRate) else {
                errorMessage = "请输入大于零的有效汇率。"
                return
            }
            guard CurrencyMath.convert(amountMinor: amount, originalCurrency: activeCurrency,
                                        baseCurrency: baseCurrency, rateText: canonical) != nil else {
                errorMessage = "汇率换算结果超出允许范围，请检查汇率。"
                return
            }
            normalizedRate = canonical
        }
        let draft = TransactionDraft(
            type: type, amountMinor: amount, transactionDate: dateString,
            categoryId: categoryId, tagIds: tagIds,
            merchant: merchant.trimmed, note: note.trimmed,
            originalCurrency: activeCurrency,
            exchangeRate: normalizedRate
        )
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = try app.transactions.save(draft: draft)
            // Set the filter-feedback marker and initial toast BEFORE publishing
            // dataVersion. 明细's task can then replace the toast with an
            // explicit "filter excludes this new bill" message without a race.
            if router.returnTab == .bills {
                app.pendingCreatedTransactionId = saved.id
            }
            let savedMessage = "已记录 \(Money.plain(amount, currencyCode: activeCurrency))，可在账单详情中继续修改"
            var rateWarning: String?
            if activeCurrency != baseCurrency, let normalizedRate {
                do {
                    _ = try app.exchangeRates.upsert(baseCurrency: baseCurrency,
                                                     currency: activeCurrency, rateText: normalizedRate)
                } catch {
                    rateWarning = "已记录账单，但常用汇率未保存：\(error.localizedDescription)"
                }
            }
            if let rateWarning {
                // A partial success needs to stay visible every time; only the
                // ordinary completion confirmation is one-time.
                app.showToast(rateWarning, style: .warning)
            } else {
                app.showSuccessToast(savedMessage, once: .savedTransaction)
            }
            app.dataDidChange()
            router.completeNewEntry()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Reference data & sheets

    private func loadReferences() async {
        do {
            let version = app.dataVersion
            let snapshot = try await app.entryReferences()
            guard !Task.isCancelled, app.dataVersion == version else { return }
            allCategoryById = snapshot.categoryByID
            duplicatesByType = snapshot.duplicatesByType
            categories = snapshot.categories
            categoryUsageStats = snapshot.usageStats
            allTags = snapshot.tags
            favorites = snapshot.favorites
            if !didApplyPrefill, let prefill = router.entryPrefill {
                didApplyPrefill = true
                type = prefill.type
                let digits = CurrencyCatalog.fractionDigits(for: prefill.originalCurrency)
                amountText = Money.decimalString(prefill.amountMinor, fractionDigits: digits)
                dateString = DateOnly.today().string
                merchant = prefill.merchant
                note = prefill.note
                let liveTagIds = Set(allTags.map(\.id))
                tagIds = prefill.tagIds.intersection(liveTagIds)
                currencyCode = prefill.originalCurrency
                if activeCurrency != baseCurrency { moreOptions = true }
                if prefill.originalCurrency != baseCurrency {
                    exchangeRateText = prefill.exchangeRate ?? ""
                } else {
                    exchangeRateText = ""
                }
                if let catId = prefill.categoryId,
                   let match = categories.first(where: { $0.id == catId && $0.type == prefill.type && $0.isActive && !$0.isSystem }),
                   !categories.contains(where: { $0.parentId == match.id }) {
                    let parentActive: Bool = {
                        guard let pid = match.parentId else { return true }
                        return categories.first(where: { $0.id == pid })?.isActive ?? false
                    }()
                    selectedCategory = parentActive ? match : nil
                } else {
                    selectedCategory = nil
                }
                selectedRoot = nil
            } else {
                if currencyCode.isEmpty {
                    currencyCode = baseCurrency
                }
                if let selected = selectedCategory,
                   let live = categories.first(where: { $0.id == selected.id }) {
                    selectedCategory = live
                } else if selectedCategory != nil {
                    selectedCategory = nil
                }
                if let root = selectedRoot {
                    selectedRoot = categories.first(where: { $0.id == root.id })
                }
            }
            loadError = nil
            loading = false
        } catch {
            guard !Task.isCancelled else { return }
            if categories.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: EntrySheet) -> some View {
        switch sheet {
        case .date:
            EntryDatePickerSheet(current: dateString) { dateString = $0.string }
        case .tags:
            TagPickerView(selectedIds: tagIds) { tagIds = $0 }
        case .merchant:
            MerchantPickerSheet(initialName: merchant) { merchant = $0 }
        case .currency:
            NavigationStack {
                CurrencyPickerView(title: "交易货币", selectedCode: activeCurrency,
                                   excludeCode: nil, onSelect: selectCurrency)
            }
        }
    }

}

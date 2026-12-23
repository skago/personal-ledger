import SwiftUI

/// Root of the central "+" tab. The entire flow is a single independent page:
/// choose a type, drill into an actual leaf category, then amount/calculator.
struct EntryFlowView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var type: TransactionType = .expense
    @State private var categories: [CategoryRecord] = []
    @State private var favorites: [CategoryRecord] = []
    @State private var recentCategories: [CategoryRecord] = []
    @State private var selectedRoot: CategoryRecord?
    @State private var selectedCategory: CategoryRecord?
    @State private var showCategoryPicker = false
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
    @FocusState private var noteFocused: Bool

    private enum EntrySheet: String, Identifiable {
        case date, tags, merchant, favorites, currency
        var id: String { rawValue }
    }

    private var baseCurrency: String {
        CurrencyCatalog.normalizedCode(app.appSettings.currency)
    }

    private var activeCurrency: String {
        currencyCode.isEmpty ? baseCurrency : currencyCode
    }

    private var allCategoryById: [String: CategoryRecord] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private var roots: [CategoryRecord] {
        categories.filter { $0.type == type && $0.parentId == nil && $0.isActive && !$0.isSystem }
            .sorted { ($0.sortOrder, $0.displayName) < ($1.sortOrder, $1.displayName) }
    }

    private var currentFavorites: [CategoryRecord] {
        favorites.filter { $0.type == type }
    }

    private var presentedCategories: [CategoryRecord] {
        guard let selectedRoot else { return roots }
        return activeChildren(of: selectedRoot)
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

    private var headerTypeTitle: String {
        if let selectedRoot { return selectedRoot.displayName }
        return type.title
    }

    private var categoryPath: String {
        guard let selectedCategory else { return "" }
        if let parentId = selectedCategory.parentId, let parent = allCategoryById[parentId] {
            return "\(parent.displayName) / \(selectedCategory.displayName)"
        }
        return selectedCategory.displayName
    }

    private var selectedTags: [TagRecord] {
        allTags.filter { tagIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            mainContent
        }
    }

    private var mainContent: some View {
        Group {
            if loading && categories.isEmpty {
                LoadingStateView(label: "正在准备记一笔…")
            } else if let loadError, categories.isEmpty {
                ErrorStateView(message: loadError) { loadReferences() }
            } else {
                content
            }
        }
        .background(Color.ledgerCanvas.ignoresSafeArea())
        .task(id: app.dataVersion) { loadReferences() }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
        .sheet(isPresented: $showCategoryPicker) {
            categoryPickerSheet
        }
        .onChange(of: showCurrencyField) { _, visible in
            guard !visible else { return }
            noteFocused = false
            currencyCode = baseCurrency
            exchangeRateText = ""
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { noteFocused = false }
                    .accessibilityIdentifier("quickEntry.noteDone")
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    amountEditor
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, dynamicTypeSize.isAccessibilitySize ? 112 : 30)
            }
            .scrollDismissesKeyboard(.interactively)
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
                    }
                    typeSwitch
                }
            } else {
                ZStack {
                    typeSwitch
                    HStack {
                        entryBackButton
                        Spacer()
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var entryBackButton: some View {
        Button {
            noteFocused = false
            router.cancelNewEntry()
        } label: {
            Image(systemName: "chevron.left")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回")
        .accessibilityIdentifier("quickEntry.back")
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
                        .foregroundStyle(selected ? option.tint : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.62 : 1)
                        .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 0 : 65,
                               maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 65,
                               minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : 34,
                               maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : 34)
                        .background(selected ? option.tint.opacity(0.13) : Color.clear, in: Capsule())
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
            }

            LazyVGrid(columns: categoryGridColumns, spacing: 16) {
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

    private var categoryGridColumns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

    private var categoryPickerSheet: some View {
        NavigationStack {
            ScrollView {
                categoryChooser
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            .background(Color.ledgerCanvas.ignoresSafeArea())
            .navigationTitle("选择分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        noteFocused = false
                        showCategoryPicker = false
                    }
                    .accessibilityIdentifier("quickEntry.category.close")
                }
            }
            .navigationDestination(isPresented: $showCategorySettings) {
                CategoryListView()
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("常用分类")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("编辑") { activeSheet = .favorites }
                    .font(.caption.weight(.medium))
                    .accessibilityIdentifier("categorySelect.editFavorites")
            }
            quickCategoryList(currentFavorites, isRecent: false)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近使用")
                .font(.subheadline.weight(.semibold))
            quickCategoryList(recentCategories, isRecent: true)
        }
    }

    @ViewBuilder
    private func quickCategoryList(_ items: [CategoryRecord], isRecent: Bool) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // A horizontal chip strip hides most of its content at very large
            // text sizes. Give every shortcut a readable full-width row so it
            // is visible and reachable without a tiny sideways gesture.
            VStack(alignment: .leading, spacing: 8) {
                ForEach(items) { category in
                    quickCategoryButton(category, isRecent: isRecent)
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { category in
                        quickCategoryButton(category, isRecent: isRecent)
                    }
                }
            }
        }
    }

    private func quickCategoryButton(_ category: CategoryRecord, isRecent: Bool) -> some View {
        Button {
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
                Text(category.displayName)
                    .font(isRecent ? .footnote.weight(.medium) : .caption.weight(.medium))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(Color(hex: category.color))
            .padding(.horizontal, 10)
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : (isRecent ? 36 : 34))
            .background(Color(hex: category.color).opacity(0.12), in: Capsule())
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil,
                   alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(L10n.localized(isRecent ? "最近使用" : "常用分类")) \(category.displayName)")
        .accessibilityIdentifier(isRecent ? "quickEntry.recent.\(category.id)" : "quickEntry.favorite.\(category.id)")
    }

    private var categorySettingsCell: some View {
        Button {
            noteFocused = false
            showCategorySettings = true
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    Circle().fill(Color.ledgerFill)
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 54, height: 54)
                Text("分类设置")
                    .font(.caption.weight(.medium))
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
        return Button {
            if children.isEmpty {
                chooseCategory(category)
            } else {
                withAnimation(.easeInOut(duration: 0.16)) { selectedRoot = category }
            }
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill(isSelected ? Color.accentColor : Color.ledgerFill)
                    if let filename = category.customIcon, let image = app.categoryIcons.image(named: filename) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 38)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: LedgerSymbols.validName(category.icon, fallback: "tag.fill"))
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(isSelected ? Color.white : Color(hex: category.color))
                    }
                }
                .frame(width: 54, height: 54)
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        Text(category.displayName)
                            .font(.footnote)
                            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.72)
                        if !children.isEmpty {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    // Keep the badge on its own line: translated labels such as
                    // "Default" are wider than the one-character Chinese badge
                    // and otherwise truncate or wrap the category name.
                    Text(L10n.localized(category.isBuiltInCategory ? "默认" : "新增"))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(category.isBuiltInCategory ? Color.secondary : Color.accentColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(
                            category.isBuiltInCategory ? Color.ledgerFill : Color.accentColor.opacity(0.12),
                            in: Capsule()
                        )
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
        let kind = L10n.localized(category.isBuiltInCategory ? "默认分类" : "新增分类")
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
        showCategoryPicker = false
        errorMessage = nil
        noteFocused = false
    }

    private func changeType(_ newType: TransactionType) {
        guard newType != type else { return }
        type = newType
        selectedCategory = nil
        selectedRoot = nil
        showCategoryPicker = false
        errorMessage = nil
        noteFocused = false
        justEvaluated = false
        refreshRecentCategories()
        // Amount, date, note, tags and merchant deliberately stay in the form.
    }

    // MARK: - Amount editor

    private var amountEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !currentFavorites.isEmpty {
                favoritesSection
            } else if !recentCategories.isEmpty {
                recentSection
            }
            categorySelector
            amountDisplay
            if showCurrencyField {
                currencyEditor
            }
            noteField
            secondaryTools
            keypad
        }
    }

    private var categorySelector: some View {
        Button {
            noteFocused = false
            selectedRoot = selectedCategory?.parentId.flatMap { allCategoryById[$0] }
            showCategoryPicker = true
        } label: {
            HStack(spacing: 10) {
                if let selectedCategory {
                    CategoryIcon(category: selectedCategory, size: 40)
                } else {
                    ZStack {
                        Circle().fill(Color.accentColor.opacity(0.12))
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 40, height: 44)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.localized(selectedCategory == nil ? "选择分类" : categoryPath))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(L10n.localized(selectedCategory == nil
                                        ? "未选择时自动记入「待分类」"
                                        : "点按更换分类"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(selectedCategory == nil
                            ? L10n.localized("选择分类；未选择时自动记入「待分类」")
                            : L10n.localized("当前分类 \(categoryPath)，点按更换分类"))
        .accessibilityIdentifier("quickEntry.category")
    }

    private var currencyEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    noteFocused = false
                    activeSheet = .currency
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "banknote")
                        Text(activeCurrency).font(.subheadline.weight(.semibold)).monospaced()
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(Color.ledgerFill, in: Capsule())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("交易货币 \(activeCurrency)")
                .accessibilityIdentifier("quickEntry.currency")
                if activeCurrency != baseCurrency {
                    Text(L10n.localized("1 \(activeCurrency) ="))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("0", text: $exchangeRateText)
                        .font(.subheadline.monospacedDigit())
                        .keyboardType(.decimalPad)
                        .focused($noteFocused)
                        .frame(width: 96)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("quickEntry.rate")
                    Text(baseCurrency)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("基准货币")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if activeCurrency != baseCurrency && exchangeRateText.trimmed.isEmpty {
                Text("未设置汇率：将按未换算保存，不计入基准货币合计。")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("quickEntry.rateMissing")
            } else if activeCurrency != baseCurrency {
                Text("汇率仅用于这笔账单；保存后会记住为此基准货币的常用汇率。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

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

    private var amountDisplay: some View {
        VStack(spacing: 2) {
            HStack {
                Text(isEnteringExpression ? "金额算式" : "金额")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("清空") {
                    clearAmount()
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, minHeight: 32)
                .accessibilityIdentifier("quickEntry.key.clear")
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if showCurrencyField {
                    Text(activeCurrency)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(amountValueText)
                    .font(.system(size: 44, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(errorMessage == nil ? Color.primary : Color.red)
                    .accessibilityLabel("金额 \(amountText.isEmpty ? "0" : amountText)")
                    .accessibilityIdentifier("quickEntry.amount")
            }
            if let errorMessage {
                Text(L10n.localized(errorMessage))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("quickEntry.error")
            } else if isEnteringExpression {
                Text("支持 + − 算式；点右下角「=」结算")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Text("输入金额或算式，点「完成」保存")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var noteField: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.alignleft")
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField("添加备注（可选）", text: $note)
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
                .accessibilityIdentifier("quickEntry.note")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color.ledgerFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var secondaryTools: some View {
        HStack(spacing: 8) {
            secondaryButton(title: tagIds.isEmpty ? "标签" : "标签 \(tagIds.count)", icon: "tag", id: "quickEntry.shortcut.tags") {
                noteFocused = false
                activeSheet = .tags
            }
            secondaryButton(title: merchant.nilIfBlank.map { "商户 · \($0)" } ?? "商户", icon: "storefront",
                            id: "quickEntry.shortcut.merchant") {
                noteFocused = false
                activeSheet = .merchant
            }
            Spacer()
        }
    }

    private func secondaryButton(title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: LedgerSymbols.validName(icon, fallback: "tag"))
                    .font(.caption)
                Text(L10n.localized(title))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .frame(minHeight: 34)
            .background(Color.ledgerFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: - Custom calculator keypad

    private var keypad: some View {
        VStack(spacing: 6) {
            keypadRow(keys: [.digit("7"), .digit("8"), .digit("9"), .date])
            keypadRow(keys: [.digit("4"), .digit("5"), .digit("6"), .operator("+")])
            keypadRow(keys: [.digit("1"), .digit("2"), .digit("3"), .operator("-")])
            if dynamicTypeSize.isAccessibilitySize {
                // “Delete” and “Done” cannot share a quarter-width key at
                // accessibility sizes without being clipped. Give the two
                // long labels their own half-width row instead.
                keypadRow(keys: [.digit("."), .digit("0")])
                keypadRow(keys: [.delete, .submit])
            } else {
                keypadRow(keys: [.digit("."), .digit("0"), .delete, .submit])
            }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .contain)
    }

    private enum Key: Hashable {
        case digit(String)
        case `operator`(String)
        case date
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
        case .date:
            keycap(title: dateKeyTitle, id: "quickEntry.key.date", font: .subheadline.weight(.semibold),
                   foreground: Color.accentColor) {
                noteFocused = false
                activeSheet = .date
            }
        case .delete:
            keycap(title: "删除", id: "quickEntry.key.delete", font: .subheadline.weight(.medium),
                   foreground: .secondary) {
                deleteLast()
            }
        case .submit:
            keycap(
                title: isEnteringExpression ? "=" : "完成",
                id: isEnteringExpression ? "quickEntry.key.equals" : "quickEntry.key.done",
                font: .headline.weight(.semibold), foreground: .white, background: Color.accentColor
            ) {
                submit()
            }
        }
    }

    private func keycap(title: String, id: String, font: Font = .title3.weight(.medium),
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
                       minHeight: dynamicTypeSize.isAccessibilitySize ? 64 : 52)
                .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            var savedMessage = "已记录 \(Money.plain(amount, currencyCode: activeCurrency))，可在账单详情中继续修改"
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

    private func loadReferences() {
        do {
            categories = try app.categories.fetchAll()
            allTags = try app.tags.fetchAll()
            favorites = try app.categories.fetchFavoriteCategories()
            refreshRecentCategories()
            if !showCurrencyField {
                currencyCode = baseCurrency
                exchangeRateText = ""
            } else if currencyCode.isEmpty {
                currencyCode = baseCurrency
            }
            loadError = nil
            loading = false

            if let selected = selectedCategory,
               let live = categories.first(where: { $0.id == selected.id }) {
                selectedCategory = live
            } else if selectedCategory != nil {
                selectedCategory = nil
            }
            if let root = selectedRoot {
                selectedRoot = categories.first(where: { $0.id == root.id })
            }
        } catch {
            if categories.isEmpty { loadError = error.localizedDescription }
            loading = false
        }
    }

    private func refreshRecentCategories() {
        recentCategories = (try? app.transactions.recentCategories(type: type, limit: 5)) ?? []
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
        case .favorites:
            NavigationStack { FavoriteCategoriesEditorView() }
        case .currency:
            NavigationStack {
                CurrencyPickerView(title: "交易货币", selectedCode: activeCurrency,
                                   excludeCode: nil, onSelect: selectCurrency)
            }
        }
    }

}

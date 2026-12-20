import SwiftUI

struct SearchFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app

    let initialFilter: SearchFilter
    let categories: [CategoryRecord]
    let tags: [TagRecord]
    let onApply: (SearchFilter) -> Void

    @State private var draft: SearchFilter
    @State private var minText: String
    @State private var maxText: String
    @State private var validationMessage: String?
    @FocusState private var amountFocused: Bool

    init(initialFilter: SearchFilter, categories: [CategoryRecord], tags: [TagRecord],
         onApply: @escaping (SearchFilter) -> Void) {
        self.initialFilter = initialFilter
        self.categories = categories
        self.tags = tags
        self.onApply = onApply
        _draft = State(initialValue: initialFilter)
        let digits = CurrencyCatalog.fractionDigits(for: CurrencyDisplay.baseCurrency)
        _minText = State(initialValue: initialFilter.minAmountMinor.map { Money.decimalString($0, fractionDigits: digits) } ?? "")
        _maxText = State(initialValue: initialFilter.maxAmountMinor.map { Money.decimalString($0, fractionDigits: digits) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                typeSection
                amountSection
                categorySection
                tagSection
                Section {
                    Button("重置全部条件", role: .destructive) { reset() }
                        .accessibilityIdentifier("filter.reset")
                } footer: {
                    Text("不同条件之间为 AND；多选分类或多选标签之间为 OR。一级分类会包含其全部二级分类。日期范围请在搜索页顶部的时间选择器调整。")
                }
            }
            .navigationTitle("筛选条件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { amountFocused = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let validationMessage {
                        Label(validationMessage, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button {
                        apply()
                    } label: {
                        Text("应用筛选条件")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("filter.apply")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
    }

    private var typeSection: some View {
        Section("收支类型") {
            HStack(spacing: 8) {
                typeButton(title: "全部", type: nil, id: "filter.type.all")
                typeButton(title: "收入", type: .income, id: "filter.type.income")
                typeButton(title: "支出", type: .expense, id: "filter.type.expense")
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        }
    }

    private func typeButton(title: String, type: TransactionType?, id: String) -> some View {
        let selected = draft.type == type
        let selectedTint = type?.tint ?? .accentColor
        return Button {
            draft.type = type
        } label: {
            Text(L10n.localized(title))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? selectedTint : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(selected ? selectedTint.opacity(0.13) : Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var amountSection: some View {
        Section {
            HStack(spacing: 10) {
                amountField(title: "最低金额", text: $minText, id: "filter.amount.min")
                amountField(title: "最高金额", text: $maxText, id: "filter.amount.max")
            }
        } header: {
            Text("金额范围")
        } footer: {
            Text("留空表示不限；上下限均包含边界。")
        }
    }

    private func amountField(title: String, text: Binding<String>, id: String) -> some View {
        HStack(spacing: 4) {
            Text(CurrencyDisplay.baseCurrency).font(.caption.monospaced()).foregroundStyle(.secondary)
            TextField(title, text: text)
                .keyboardType(.decimalPad)
                .focused($amountFocused)
                .font(.subheadline)
                .accessibilityIdentifier(id)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 38)
        .background(Color(uiColor: .secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onChange(of: text.wrappedValue) { _, newValue in
            let cleaned = sanitizeAmountBound(newValue)
            if cleaned != newValue { text.wrappedValue = cleaned }
        }
    }

    private var categorySection: some View {
        Section("分类") {
            NavigationLink {
                FilterCategorySelectionView(selected: $draft.categoryIds,
                                            type: draft.type,
                                            categories: categories)
            } label: {
                HStack {
                    Text("选择分类")
                    Spacer()
                    Text(L10n.localized(categorySummary))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityIdentifier("filter.categories")
        }
    }

    private var tagSection: some View {
        Section {
            NavigationLink {
                FilterTagSelectionView(selected: $draft.tagIds, tags: tags)
            } label: {
                HStack {
                    Text("选择标签")
                    Spacer()
                    Text(L10n.localized(tagSummary))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityIdentifier("filter.tags")
        } header: {
            Text("标签")
        } footer: {
            Text("选择多个分类或标签时，匹配其中任意一个即符合该维度。")
        }
    }

    private var categorySummary: String {
        if draft.categoryIds.isEmpty { return "不限" }
        if draft.categoryIds.count == 1, let id = draft.categoryIds.first,
           let category = categories.first(where: { $0.id == id }) {
            return category.displayName
        }
        return "已选 \(draft.categoryIds.count) 项"
    }

    private var tagSummary: String {
        if draft.tagIds.isEmpty { return "不限" }
        if draft.tagIds.count == 1, let id = draft.tagIds.first,
           let tag = tags.first(where: { $0.id == id }) {
            return tag.name
        }
        return "已选 \(draft.tagIds.count) 项"
    }

    private func sanitizeAmountBound(_ raw: String) -> String {
        let value = raw.replacingOccurrences(of: "。", with: ".").filter { $0.isNumber || $0 == "." }
        var result = ""
        var dot = false
        for character in value {
            if character == "." {
                if dot { continue }
                dot = true
            }
            result.append(character)
        }
        return result
    }

    private func reset() {
        let start = draft.startDate
        let end = draft.endDate
        draft = SearchFilter(startDate: start, endDate: end)
        minText = ""
        maxText = ""
        validationMessage = nil
    }

    private func parseBound(_ raw: String) -> Int64? {
        let value = raw.trimmed
        if value.isEmpty { return nil }
        if value.allSatisfy({ $0 == "0" || $0 == "." }) { return 0 }
        return Money.parse(value, allowFormatting: true, fractionDigits: CurrencyCatalog.fractionDigits(for: CurrencyDisplay.baseCurrency))
    }

    private func apply() {
        validationMessage = nil
        let minValue: Int64?
        let maxValue: Int64?
        let minTrim = minText.trimmed
        let maxTrim = maxText.trimmed
        if !minTrim.isEmpty {
            guard let parsed = parseBound(minTrim) else {
                validationMessage = "最低金额格式无效，请输入非负金额（最多两位小数）。"
                return
            }
            minValue = parsed
        } else { minValue = nil }
        if !maxTrim.isEmpty {
            guard let parsed = parseBound(maxTrim) else {
                validationMessage = "最高金额格式无效，请输入非负金额（最多两位小数）。"
                return
            }
            maxValue = parsed
        } else { maxValue = nil }
        if let minValue, let maxValue, minValue > maxValue {
            validationMessage = "最低金额不能高于最高金额。"
            return
        }
        if let minValue, minValue > Money.maxMinor {
            validationMessage = "金额超出允许范围。"
            return
        }
        if let maxValue, maxValue > Money.maxMinor {
            validationMessage = "金额超出允许范围。"
            return
        }
        finishApply(min: minValue, max: maxValue)
    }

    private func finishApply(min: Int64?, max: Int64?) {
        draft.minAmountMinor = min
        draft.maxAmountMinor = max
        onApply(draft)
        dismiss()
    }
}

struct FilterCategorySelectionView: View {
    @Binding var selected: Set<String>
    let type: TransactionType?
    let categories: [CategoryRecord]

    @State private var level: FilterCategoryLevel = .primary

    private var types: [TransactionType] { type.map { [$0] } ?? TransactionType.allCases }
    private var roots: [CategoryRecord] { categories.filter { $0.parentId == nil } }

    var body: some View {
        List {
            Section {
                Picker("分类层级", selection: $level) {
                    ForEach(FilterCategoryLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("filter.categoryLevel")
            } footer: {
                Text(level == .primary
                     ? "一级分类会包含其下全部二级分类。"
                     : "二级分类只匹配具体末级分类；一级平级叶子分类也会列在这里。")
            }

            ForEach(types) { currentType in
                let items = categories(for: currentType, level: level)
                Section(L10n.localized("\(currentType == .expense ? "支出" : "收入") · \(level.title)")) {
                    ForEach(items) { category in
                        row(category)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("选择分类")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func categories(for type: TransactionType, level: FilterCategoryLevel) -> [CategoryRecord] {
        let typed = categories.filter { $0.type == type }
        switch level {
        case .primary:
            return typed.filter { $0.parentId == nil }
                .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        case .secondary:
            let childIds = Set(typed.compactMap(\.parentId))
            let parentOrder = Dictionary(uniqueKeysWithValues: roots.enumerated().map { ($0.element.id, $0.offset) })
            return typed.filter { !childIds.contains($0.id) }
                .sorted { lhs, rhs in
                    let lp = lhs.parentId.flatMap { parentOrder[$0] } ?? Int.max
                    let rp = rhs.parentId.flatMap { parentOrder[$0] } ?? Int.max
                    if lp != rp { return lp < rp }
                    return (lhs.sortOrder, lhs.name) < (rhs.sortOrder, rhs.name)
                }
        }
    }

    private func row(_ category: CategoryRecord) -> some View {
        let isSelected = selected.contains(category.id)
        let hasChildren = categories.contains { $0.parentId == category.id }
        let parentName = category.parentId.flatMap { id in categories.first { $0.id == id }?.displayName }
        return Button {
            if isSelected { selected.remove(category.id) } else { selected.insert(category.id) }
        } label: {
            HStack(spacing: 10) {
                CategoryIcon(category: category, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(category.displayName).foregroundStyle(.primary)
                    if level == .secondary, let parentName {
                        Text(parentName).font(.caption2).foregroundStyle(.secondary)
                    }
                    if !category.isActive {
                        Text("已停用（历史账单仍参与）").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if level == .primary && hasChildren {
                    Text("含全部子分类")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("filter.category.\(category.id)")
    }
}

enum FilterCategoryLevel: String, CaseIterable, Identifiable {
    case primary
    case secondary

    var id: String { rawValue }
    var title: String { self == .primary ? L10n.localized("一级分类") : L10n.localized("二级分类") }
}

struct FilterTagSelectionView: View {
    @Binding var selected: Set<String>
    let tags: [TagRecord]

    var body: some View {
        List {
            if tags.isEmpty {
                EmptyStateView(icon: "tag", title: "还没有标签",
                               message: "到「管理 → 标签管理」创建标签后即可筛选。")
            } else {
                ForEach(tags) { tag in
                    let isSelected = selected.contains(tag.id)
                    Button {
                        if isSelected { selected.remove(tag.id) } else { selected.insert(tag.id) }
                    } label: {
                        HStack(spacing: 10) {
                            Circle().fill(Color(hex: tag.color)).frame(width: 11, height: 11)
                            Text(tag.name).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("filter.tag.\(tag.id)")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("选择标签")
        .navigationBarTitleDisplayMode(.inline)
    }
}

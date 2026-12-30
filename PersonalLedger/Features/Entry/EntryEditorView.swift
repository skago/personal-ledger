import SwiftUI

enum EntryEditorMode: Equatable {
    case new
    case edit(String)

    var editingId: String? {
        if case .edit(let id) = self { return id }
        return nil
    }
    var isEditing: Bool { editingId != nil }
}

struct EntryEditorView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let mode: EntryEditorMode

    private enum InputField: Hashable {
        case amount, merchant, note, rate
    }

    @State private var draft = TransactionDraft()
    @State private var amountText = ""
    @State private var baselineDraft: TransactionDraft?
    @State private var baselineAmountText = ""
    @State private var categories: [CategoryRecord] = []
    @State private var tags: [TagRecord] = []
    @State private var favoriteCategories: [CategoryRecord] = []
    @State private var originalCategoryId: String?
    @State private var originalType: TransactionType?
    @State private var loadedDetail: TransactionDetails?
    @State private var didLoad = false
    @State private var loading = true
    @State private var loadError: String?
    @State private var attemptedSave = false
    @State private var isSaving = false
    @State private var saveErrorMessage: String?
    @State private var showCategoryPicker = false
    @State private var showTagPicker = false
    @State private var showDatePicker = false
    @State private var showCurrencyPicker = false
    @State private var showDiscardAlert = false
    @State private var showDeleteAlert = false
    @State private var showMetadata = false
    @FocusState private var focusedField: InputField?

    var body: some View {
        Group {
            if loading {
                LoadingStateView(label: mode.isEditing ? "正在读取账单…" : "准备记一笔…")
            } else if let loadError {
                ErrorStateView(message: loadError) {
                    loadInitial()
                }
            } else {
                editor
            }
        }
        .navigationTitle(mode.isEditing ? "编辑账单" : "记一笔")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar { editorToolbar }
        .task(id: app.dataVersion) {
            if didLoad {
                reloadOptions()
            } else {
                loadInitial()
            }
        }
        .sheet(isPresented: $showCategoryPicker) {
            CategoryPickerView(type: draft.type, selectedId: draft.categoryId) { category in
                draft.categoryId = category.id
            }
        }
        .sheet(isPresented: $showTagPicker) {
            TagPickerView(selectedIds: draft.tagIds) { ids in
                draft.tagIds = ids
            }
        }
        .sheet(isPresented: $showDatePicker) {
            EntryDatePickerSheet(current: draft.transactionDate) { date in
                draft.transactionDate = date.string
            }
        }
        .sheet(isPresented: $showCurrencyPicker) {
            NavigationStack {
                CurrencyPickerView(title: "交易货币", selectedCode: activeCurrency) { code in
                    selectCurrency(code)
                }
            }
        }
        .alert("放弃未保存的内容？", isPresented: $showDiscardAlert) {
            Button("继续编辑", role: .cancel) {}
            Button("放弃", role: .destructive) { performCancel() }
        } message: {
            Text(mode.isEditing ? "尚未保存的修改将丢失。" : "这笔账单还没有保存。")
        }
        .alert("保存失败", isPresented: saveErrorBinding, presenting: saveErrorMessage) { _ in
            Button("知道了", role: .cancel) { saveErrorMessage = nil }
        } message: { message in
            Text(L10n.localized(message))
        }
        .alert("删除这笔账单？", isPresented: $showDeleteAlert) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { deleteEditingTransaction() }
        } message: {
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                requestCancel()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")
            .accessibilityIdentifier("entry.cancel")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("保存") { save() }
                .fontWeight(.semibold)
                .disabled(isSaving || loading || loadError != nil)
                .accessibilityIdentifier("entry.save")
        }
    }

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                typeSelector
                amountSection
                currencySection
                categorySection
                detailsCard
                Button {
                    save()
                } label: {
                    Label(mode.isEditing ? "保存修改" : "保存账单", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSaving)
                .padding(.top, 2)
                .accessibilityIdentifier("entry.saveBottom")

                if let saveErrorMessage {
                    InlineNotice(icon: "exclamationmark.triangle.fill", text: saveErrorMessage, tint: .orange)
                }

                if mode.isEditing, let detail = loadedDetail {
                    editSecondaryActions(detail)
                    editMetadataCard(detail)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focusedField != nil {
                HStack {
                    Spacer()
                    Button {
                        focusedField = nil
                    } label: {
                        Label("完成", systemImage: "keyboard.chevron.compact.down")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 38)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("entry.keyboardDone")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(.bar)
            }
        }
        .background(Color.ledgerCanvas)
        .onAppear {
            if !mode.isEditing {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    focusedField = .amount
                }
            }
        }
    }

    private var typeSelector: some View {
        HStack(spacing: 0) {
            ForEach(TransactionType.allCases) { type in
                let selected = draft.type == type
                Button {
                    changeType(to: type)
                } label: {
                    Text(type.title)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? type.tint : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.62 : 1)
                        .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 0 : 92,
                               maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 92,
                               minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : 36,
                               maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : 36)
                        .background(selected ? type.softTint : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("entry.type.\(type.rawValue)")
            }
        }
        .padding(3)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
        .frame(maxWidth: .infinity)
    }

    private var baseCurrency: String {
        CurrencyCatalog.normalizedCode(app.appSettings.currency)
    }

    private var activeCurrency: String {
        let raw = draft.originalCurrency.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return raw.isEmpty ? baseCurrency : CurrencyCatalog.normalizedCode(raw, fallback: baseCurrency)
    }

    private var currencySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    focusedField = nil
                    showCurrencyPicker = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "banknote")
                        Text(activeCurrency).font(.subheadline.weight(.semibold)).monospaced()
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("交易货币 \(activeCurrency)")
                .accessibilityIdentifier("entry.currency")
                if activeCurrency != baseCurrency {
                    Text(L10n.localized("1 \(activeCurrency) =")).font(.caption).foregroundStyle(.secondary)
                    TextField("0", text: Binding(
                        get: { draft.exchangeRate ?? "" },
                        set: { draft.exchangeRate = $0 }
                    ))
                    .font(.subheadline.monospacedDigit())
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .rate)
                    .frame(width: 100)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("entry.rate")
                    Text(baseCurrency).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("基准货币").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if activeCurrency != baseCurrency && (draft.exchangeRate ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("未设置汇率：将按未换算保存，不计入基准货币合计。")
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
    }

    private func selectCurrency(_ code: String) {
        focusedField = nil
        let normalized = CurrencyCatalog.normalizedCode(code)
        draft.originalCurrency = normalized
        if normalized == baseCurrency {
            draft.exchangeRate = nil
        } else if let record = try? app.exchangeRates.fetch(baseCurrency: baseCurrency, currency: normalized) {
            draft.exchangeRate = record.rate
        } else {
            draft.exchangeRate = ""
        }
    }

    private var amountSection: some View {
        VStack(spacing: 4) {
            Text(L10n.localized("金额（\(activeCurrency)）"))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(activeCurrency)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField(String(repeating: "0", count: 1) + (CurrencyCatalog.fractionDigits(for: activeCurrency) > 0 ? "." + String(repeating: "0", count: CurrencyCatalog.fractionDigits(for: activeCurrency)) : ""), text: $amountText)
                    .font(.system(size: 40, weight: .semibold))
                    .monospacedDigit()
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .amount)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
                    .accessibilityLabel("金额")
                    .accessibilityIdentifier("entry.amount")
                    .onChange(of: amountText) { _, newValue in
                        let cleaned = sanitizeAmount(newValue)
                        if cleaned != newValue { amountText = cleaned }
                    }
            }
            .frame(maxWidth: .infinity)

            if let message = amountValidationMessage(showEmpty: attemptedSave || !amountText.isEmpty) {
                Label(L10n.localized(message), systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("entry.amountError")
            } else {
                Text(L10n.localized(amountHint))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var amountHint: String {
        if amountText.isEmpty { return "输入金额即可保存；未选择分类会自动记入「待分类」" }
        return "金额将精确保存到分"
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("选择分类")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    showCategoryPicker = true
                } label: {
                    HStack(spacing: 2) {
                        Text("全部分类")
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.caption.weight(.medium))
                }
                .accessibilityIdentifier("entry.categories.all")
            }
            let grid = categoryGridItems
            if grid.isEmpty {
                Text("这个收支类型还没有可用分类。请到「管理 → 分类管理」中创建。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                    ForEach(grid) { category in
                        categoryCell(category)
                    }
                }
            }
            if let message = categoryValidationMessage() {
                Label(L10n.localized(message), systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("entry.categoryError")
            } else if draft.categoryId == nil {
                Text("未选择时自动记入「待分类」")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("entry.categoryFallbackHint")
            }
        }
    }

    private func categoryCell(_ category: CategoryRecord) -> some View {
        let selected = draft.categoryId == category.id
        return Button {
            draft.categoryId = category.id
        } label: {
            VStack(spacing: 5) {
                CategoryIcon(category: category, size: 42)
                Text(category.displayName)
                    .font(.caption)
                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(selected ? Color.accentColor.opacity(0.07) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.displayName)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("entry.category.\(category.id)")
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            Button {
                focusedField = nil
                showDatePicker = true
            } label: {
                detailRowLabel(icon: "calendar", title: "日期") {
                    HStack(spacing: 4) {
                        Text(dateLabel)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("entry.date")

            Divider().padding(.leading, 38)

            Button {
                focusedField = nil
                showTagPicker = true
            } label: {
                detailRowLabel(icon: "tag", title: "标签") {
                    HStack(spacing: 4) {
                        Text(selectedTagNames.isEmpty ? "选择标签" : selectedTagNames.joined(separator: "、"))
                            .font(.subheadline)
                            .foregroundStyle(selectedTagNames.isEmpty ? Color.secondary : Color.primary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("entry.tags")

            Divider().padding(.leading, 38)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "storefront")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                TextField("商户 / 对象（可选）", text: $draft.merchant)
                    .font(.subheadline)
                    .focused($focusedField, equals: .merchant)
                    .submitLabel(.done)
                    .accessibilityIdentifier("entry.merchant")
            }
            .padding(.vertical, 14)

            Divider().padding(.leading, 38)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "text.alignleft")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                    .padding(.top, 3)
                    .accessibilityHidden(true)
                TextField("备注（可选）", text: $draft.note, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(2...5)
                    .focused($focusedField, equals: .note)
                    .accessibilityIdentifier("entry.note")
            }
            .padding(.vertical, 14)
        }
        .padding(.horizontal, 12)
        .background(Color(uiColor: .secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func detailRowLabel<Content: View>(
        icon: String, title: String, @ViewBuilder trailing: () -> Content
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(L10n.localized(title))
                .font(.subheadline)
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    // MARK: - Derived values

    private var categoryGridItems: [CategoryRecord] {
        var result = favoriteCategories.filter { $0.type == draft.type }
        if let selectedId = draft.categoryId,
           let selected = categories.first(where: { $0.id == selectedId }),
           !result.contains(where: { $0.id == selected.id }) {
            result.insert(selected, at: 0)
        }
        return Array(result.prefix(8))
    }

    private var selectedTagNames: [String] {
        tags.filter { draft.tagIds.contains($0.id) }.map(\.name)
    }

    private var dateLabel: String {
        guard let date = DateOnly(string: draft.transactionDate) else { return draft.transactionDate }
        return mode.isEditing ? DateDisplay.fullDayTitle(date) : DateDisplay.dayTitle(date)
    }

    private var isDirty: Bool {
        guard didLoad, let baselineDraft else { return false }
        return draft != baselineDraft || amountText != baselineAmountText
    }

    private var saveErrorBinding: Binding<Bool> {
        Binding(get: { saveErrorMessage != nil }, set: { if !$0 { saveErrorMessage = nil } })
    }

    // MARK: - Loading

    private func loadInitial() {
        loading = true
        loadError = nil
        do {
            switch mode {
            case .new:
                var fresh = TransactionDraft()
                fresh.type = app.appSettings.defaultType
                fresh.transactionDate = DateOnly.today().string
                fresh.originalCurrency = baseCurrency
                draft = fresh
                amountText = ""
                originalCategoryId = nil
                originalType = nil
                categories = try app.categories.fetchAll()
                tags = try app.tags.fetchAll()
                favoriteCategories = try app.categories.fetchFavoriteCategories().filter { $0.type == draft.type }
                draft.categoryId = favoriteCategories.first?.id
                baselineDraft = draft
                baselineAmountText = amountText
            case .edit(let id):
                guard let detail = try app.transactions.fetch(id: id) else {
                    throw LedgerError.notFound("这笔账单不存在，可能已被删除。")
                }
                loadedDetail = detail
                draft = TransactionDraft(transaction: detail.transaction, tagIds: Set(detail.tags.map(\.id)))
                amountText = Money.decimalString(detail.transaction.amountMinor,
                                                  fractionDigits: CurrencyCatalog.fractionDigits(for: detail.transaction.effectiveOriginalCurrency))
                originalCategoryId = detail.category.id
                originalType = detail.transaction.type
                categories = try app.categories.fetchAll()
                tags = try app.tags.fetchAll()
                favoriteCategories = try app.categories.fetchFavoriteCategories().filter { $0.type == draft.type }
                baselineDraft = draft
                baselineAmountText = amountText
            }
            didLoad = true
            loading = false
        } catch {
            loading = false
            loadError = error.localizedDescription
        }
    }

    private func reloadOptions() {
        do {
            categories = try app.categories.fetchAll()
            tags = try app.tags.fetchAll()
            favoriteCategories = try app.categories.fetchFavoriteCategories().filter { $0.type == draft.type }
            // If a referenced tag disappeared while this form was open, drop it
            // rather than writing an invalid relationship.
            let liveTagIds = Set(tags.map(\.id))
            draft.tagIds = draft.tagIds.intersection(liveTagIds)
            // A selected category that was deleted invalidates the selection.
            if let selected = draft.categoryId, !categories.contains(where: { $0.id == selected }) {
                draft.categoryId = nil
            }
        } catch {
            app.showToast("刷新选项失败：\(error.localizedDescription)", style: .failure)
        }
    }

    // MARK: - Actions

    private func changeType(to type: TransactionType) {
        guard draft.type != type else { return }
        draft.type = type
        if mode.isEditing {
            if type != originalType || draft.categoryId != originalCategoryId {
                draft.categoryId = nil
            }
        } else {
            let favorites = (try? app.categories.fetchFavoriteCategories())?.filter { $0.type == type } ?? []
            favoriteCategories = favorites
            draft.categoryId = favorites.first?.id
        }
    }

    private func editSecondaryActions(_ detail: TransactionDetails) -> some View {
        HStack(spacing: 10) {
            Button {
                focusedField = nil
                router.openRepeatEntry(from: detail)
            } label: {
                Label("再记一笔", systemImage: "doc.on.doc")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(.accentColor)
            .disabled(isSaving)
            .accessibilityIdentifier("entry.duplicate")

            Button(role: .destructive) {
                focusedField = nil
                showDeleteAlert = true
            } label: {
                Label("删除账单", systemImage: "trash")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(isSaving)
            .accessibilityIdentifier("entry.delete")
        }
    }

    private func editMetadataCard(_ detail: TransactionDetails) -> some View {
        let tx = detail.transaction
        let isForeign = tx.effectiveOriginalCurrency != tx.effectiveBaseCurrency
        return DisclosureGroup(isExpanded: $showMetadata) {
            VStack(spacing: 0) {
                if isForeign {
                    metadataRow(title: "基准货币", value: tx.effectiveBaseCurrency)
                    Divider()
                    if let base = tx.statisticalBaseMinor {
                        metadataRow(
                            title: "换算金额",
                            value: Money.plain(base, currencyCode: tx.effectiveBaseCurrency)
                        )
                    } else {
                        metadataRow(title: "换算金额", value: L10n.localized("未换算"), tint: .orange)
                    }
                    Divider()
                    metadataRow(title: "汇率来源", value: tx.rateSourceLabel)
                    if let recorded = tx.rateRecordedAt {
                        Divider()
                        metadataRow(title: "汇率记录时间", value: DateDisplay.timestamp(recorded))
                    }
                    Divider()
                }
                metadataRow(title: "创建时间", value: DateDisplay.timestamp(tx.createdAt))
                Divider()
                metadataRow(title: "最后修改", value: DateDisplay.timestamp(tx.updatedAt))
            }
            .padding(.top, 6)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("记录信息")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.ledgerCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("entry.metadata")
    }

    private func metadataRow(title: String, value: String, tint: Color = .secondary) -> some View {
        HStack {
            Text(L10n.localized(title))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 10)
            Text(value)
                .font(.caption)
                .foregroundStyle(tint)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 7)
    }

    private func deleteEditingTransaction() {
        guard let editingId = mode.editingId else { return }
        do {
            try app.transactions.delete(id: editingId)
            app.dataDidChange()
            app.showSuccessToast("已删除账单", once: .deletedTransaction)
            dismiss()
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)", style: .failure)
        }
    }

    private func requestCancel() {
        focusedField = nil
        if isDirty { showDiscardAlert = true } else { performCancel() }
    }

    private func performCancel() {
        if mode.isEditing {
            dismiss()
        } else {
            router.cancelNewEntry()
        }
    }

    private func sanitizeAmount(_ raw: String) -> String {
        var value = raw.replacingOccurrences(of: "。", with: ".")
        value = String(value.filter { $0.isNumber || $0 == "." })
        var result = ""
        var dotSeen = false
        for character in value {
            if character == "." {
                if dotSeen { continue }
                dotSeen = true
            }
            result.append(character)
        }
        if result.hasPrefix(".") { result = "0" + result }
        return result
    }

    private func amountValidationMessage(showEmpty: Bool) -> String? {
        let value = amountText.trimmed
        if value.isEmpty { return showEmpty ? "请输入金额。" : nil }
        let digits = CurrencyCatalog.fractionDigits(for: activeCurrency)
        if let dot = value.firstIndex(of: ".") {
            let fraction = value[value.index(after: dot)...]
            if fraction.count > digits { return "金额最多保留\(digits)位小数。" }
        }
        guard let minor = Money.parse(value, fractionDigits: digits) else {
            if Money.exceedsMaximum(value, fractionDigits: digits) { return "金额超出允许范围。" }
            return "金额必须大于零。"
        }
        if minor > Money.maxMinor { return "金额超出允许范围。" }
        return nil
    }

    private func categoryValidationMessage() -> String? {
        guard let id = draft.categoryId, let category = categories.first(where: { $0.id == id }) else {
            // No selection is valid: save() lets the repository use the
            // matching system 「待分类」.
            return nil
        }
        if category.type != draft.type {
            return "分类与收支类型不匹配，请重新选择。"
        }
        // Editing an old bill may keep its original now-inactive category.
        if mode.isEditing, category.id == originalCategoryId, draft.type == originalType {
            return nil
        }
        if !isSelectable(category) {
            return "所选分类已停用或包含子分类，请重新选择。"
        }
        return nil
    }

    private func isSelectable(_ category: CategoryRecord) -> Bool {
        guard category.isActive, category.type == draft.type else { return false }
        if categories.contains(where: { $0.parentId == category.id }) { return false }
        if let parentId = category.parentId {
            guard let parent = categories.first(where: { $0.id == parentId }) else { return false }
            return parent.isActive
        }
        return true
    }

    private func save() {
        guard !isSaving else { return }
        focusedField = nil
        attemptedSave = true
        if let message = amountValidationMessage(showEmpty: true) {
            saveErrorMessage = message
            return
        }
        if let message = categoryValidationMessage() {
            saveErrorMessage = message
            return
        }
        let digits = CurrencyCatalog.fractionDigits(for: activeCurrency)
        guard let amount = Money.parse(amountText.trimmed, fractionDigits: digits) else {
            saveErrorMessage = "请输入有效金额。"
            return
        }
        guard let date = DateOnly(string: draft.transactionDate) else {
            saveErrorMessage = "请选择有效的账单日期。"
            return
        }
        var normalized = draft
        normalized.originalCurrency = activeCurrency
        if activeCurrency != baseCurrency {
            let trimmedRate = (normalized.exchangeRate ?? "").trimmed
            if !trimmedRate.isEmpty {
                guard let canonical = CurrencyMath.canonicalRate(trimmedRate),
                      CurrencyMath.convert(amountMinor: amount, originalCurrency: activeCurrency,
                                            baseCurrency: baseCurrency, rateText: canonical) != nil else {
                    saveErrorMessage = "请输入大于零的有效汇率。"
                    return
                }
                normalized.exchangeRate = canonical
            } else {
                normalized.exchangeRate = nil
            }
        } else {
            normalized.exchangeRate = nil
        }
        normalized.amountMinor = amount
        normalized.transactionDate = date.string
        normalized.merchant = draft.merchant.trimmed
        normalized.note = draft.note.trimmed
        isSaving = true
        defer { isSaving = false }
        do {
            if let editingId = mode.editingId {
                try app.transactions.save(draft: normalized, editing: editingId)
                if activeCurrency != baseCurrency, let rate = normalized.exchangeRate {
                    _ = try? app.exchangeRates.upsert(baseCurrency: baseCurrency,
                                                       currency: activeCurrency, rateText: rate)
                }
                app.dataDidChange()
                app.showSuccessToast("已更新账单", once: .updatedTransaction)
                dismiss()
            } else {
                try app.transactions.save(draft: normalized)
                if activeCurrency != baseCurrency, let rate = normalized.exchangeRate {
                    _ = try? app.exchangeRates.upsert(baseCurrency: baseCurrency,
                                                       currency: activeCurrency, rateText: rate)
                }
                app.dataDidChange()
                app.showSuccessToast("已保存账单", once: .savedTransaction)
                router.completeNewEntry()
            }
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }
}

// MARK: - Date picker sheet

struct EntryDatePickerSheet: View {
    let current: String
    let onSelect: (DateOnly) -> Void

    init(current: String, onSelect: @escaping (DateOnly) -> Void) {
        self.current = current
        self.onSelect = onSelect
    }

    var body: some View {
        WheelDatePickerSheet(
            current: DateOnly(string: current) ?? .today(),
            title: "选择日期",
            confirmIdentifier: "entry.date.done",
            wheelPrefix: "entry.date",
            showsQuickButtons: true,
            onSelect: onSelect
        )
    }
}

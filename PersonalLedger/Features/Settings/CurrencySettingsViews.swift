import SwiftUI

struct CurrencyPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selectedCode: String
    var excludeCode: String? = nil
    var autoDismiss = true
    let onSelect: (String) -> Void

    @State private var query = ""

    private var options: [CurrencyDefinition] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return CurrencyCatalog.allCodes
            .filter { $0 != excludeCode }
            .filter { needle.isEmpty || $0.lowercased().contains(needle) ||
                CurrencyCatalog.name(for: $0).lowercased().contains(needle) }
            .map { CurrencyCatalog.definition(for: $0) }
    }

    var body: some View {
        List(options) { definition in
            Button {
                onSelect(definition.code)
                if autoDismiss { dismiss() }
            } label: {
                HStack(spacing: 12) {
                    Text(definition.code)
                        .font(.body.monospaced())
                        .foregroundStyle(.primary)
                        .frame(width: 54, alignment: .leading)
                    Text(definition.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if definition.code == selectedCode {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(definition.code) \(definition.name)")
            .accessibilityIdentifier("currency.option.\(definition.code)")
        }
        .listStyle(.plain)
        .navigationTitle(L10n.localized(title))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜索货币代码或名称")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
                    .accessibilityIdentifier("currency.picker.cancel")
            }
        }
    }
}

struct CurrencySettingsView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(EntryCurrencyPreference.key) private var showEntryCurrency = false

    @State private var rates: [ExchangeRateRecord] = []
    @State private var showBaseFlow = false

    private var baseCurrency: String {
        CurrencyCatalog.normalizedCode(app.appSettings.currency)
    }

    var body: some View {
        List {
            Section {
                Toggle("记一笔时显示交易货币", isOn: $showEntryCurrency)
                    .accessibilityIdentifier("currency.entry.showField")
            } header: {
                Text("交易货币输入")
            } footer: {
                Text("默认关闭：记一笔只使用基准货币，不显示币种和汇率输入。开启后可在记一笔选择其它币种并填写汇率；编辑已有外币账单不受影响。")
            }

            Section {
                Button {
                    showBaseFlow = true
                } label: {
                    HStack(spacing: 10) {
                        Text(baseCurrency).font(.body.monospaced().weight(.semibold))
                        Text(CurrencyCatalog.name(for: baseCurrency))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("基准货币 \(baseCurrency)")
                .accessibilityIdentifier("currency.base.pick")
            } header: {
                Text("基准货币")
            } footer: {
                Text("所有汇总都折算为基准货币。交易可以使用其他货币，每笔账单保存自己的汇率快照；修改常用汇率不会改变历史账单。")
            }

            Section {
                if rates.isEmpty {
                    Text("还没有常用汇率。添加后，记账时选择该货币会自动预填汇率。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(rates) { rate in
                    NavigationLink {
                        ExchangeRateEditorView(baseCurrency: baseCurrency, existing: rate)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.localized("1 \(rate.currency) = \(rate.rate) \(rate.baseCurrency)"))
                                .font(.subheadline.monospacedDigit())
                            Text(rate.currency)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("currency.rate.row.\(rate.currency)")
                }
                NavigationLink {
                    ExchangeRateEditorView(baseCurrency: baseCurrency, existing: nil)
                } label: {
                    Label("添加汇率", systemImage: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
                .accessibilityIdentifier("currency.rate.add")
            } header: {
                Text("常用汇率（1 外币 = ? 基准货币）")
            } footer: {
                Text("常用汇率只是后续记账的预填值，不会自动改动已保存的交易。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("货币与汇率")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.dataVersion) { load() }
        .sheet(isPresented: $showBaseFlow) {
            NavigationStack {
                BaseCurrencySelectionFlow(currentBase: baseCurrency)
            }
        }
    }

    private func load() {
        do {
            rates = try app.exchangeRates.fetchAll(baseCurrency: baseCurrency)
        } catch {
            app.showToast("读取汇率失败：\(error.localizedDescription)", style: .failure)
        }
    }
}

struct BaseCurrencySelectionFlow: View {
    @Environment(\.dismiss) private var dismiss
    let currentBase: String
    @State private var newBase: String?

    var body: some View {
        Group {
            if let newBase {
                BaseCurrencyChangeSheet(currentBase: currentBase, newBase: newBase)
            } else {
                CurrencyPickerView(title: "选择基准货币", selectedCode: currentBase,
                                   autoDismiss: false) { code in
                    if code == currentBase {
                        dismiss()
                    } else {
                        newBase = code
                    }
                }
            }
        }
    }
}

struct ExchangeRateEditorView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let baseCurrency: String
    let existing: ExchangeRateRecord?

    @State private var currency: String
    @State private var rateText: String
    @State private var showCurrencyPicker = false
    @State private var errorMessage: String?
    @State private var showDeleteConfirmation = false

    init(baseCurrency: String, existing: ExchangeRateRecord? = nil) {
        self.baseCurrency = CurrencyCatalog.normalizedCode(baseCurrency)
        self.existing = existing
        if let existing {
            _currency = State(initialValue: existing.currency)
            _rateText = State(initialValue: existing.rate)
        } else {
            let initial = CurrencyCatalog.preferredCodes.first { $0 != baseCurrency } ?? "USD"
            _currency = State(initialValue: initial)
            _rateText = State(initialValue: "")
        }
    }

    var body: some View {
        Form {
            Section {
                if existing == nil {
                    Button {
                        showCurrencyPicker = true
                    } label: {
                        HStack {
                            Text("币种").foregroundStyle(.primary)
                            Spacer()
                            Text(currency).monospaced()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("currency.rate.currency")
                } else {
                    HStack {
                        Text("币种")
                        Spacer()
                        Text(currency).monospaced()
                    }
                }
                HStack(spacing: 8) {
                    Text(L10n.localized("1 \(currency) ="))
                    TextField("0", text: $rateText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospacedDigit())
                        .accessibilityIdentifier("currency.rate.value")
                    Text(baseCurrency).foregroundStyle(.secondary)
                }
            } header: {
                Text("汇率")
            } footer: {
                Text(L10n.localized("输入 1 单位所选货币可兑换多少 \(baseCurrency)。只接受大于零的十进制数，不能使用货币符号。"))
            }

            Section {
                Button("保存汇率") { save() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("currency.rate.save")
                if existing != nil {
                    Button("删除汇率", role: .destructive) { showDeleteConfirmation = true }
                        .accessibilityIdentifier("currency.rate.delete")
                }
            }
        }
        .navigationTitle(existing == nil ? "添加汇率" : "编辑汇率")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCurrencyPicker) {
            NavigationStack {
                CurrencyPickerView(title: "选择汇率币种", selectedCode: currency,
                                   excludeCode: baseCurrency) { code in
                    currency = code
                }
            }
        }
        .alert("保存失败", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
        .confirmationDialog("删除这条常用汇率？", isPresented: $showDeleteConfirmation) {
            Button("删除", role: .destructive) { deleteRate() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后，已有账单保存的汇率快照不会被修改。")
        }
    }

    private func save() {
        do {
            _ = try app.exchangeRates.upsert(baseCurrency: baseCurrency, currency: currency,
                                             rateText: rateText)
            app.dataDidChange()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteRate() {
        guard let existing else { return }
        do {
            try app.exchangeRates.delete(id: existing.id)
            app.dataDidChange()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct BaseCurrencyChangeSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let currentBase: String
    let newBase: String

    @State private var required: [String] = []
    @State private var inputs: [String: String] = [:]
    @State private var loaded = false
    @State private var showConfirmation = false
    @State private var errorMessage: String?

    private var allRatesValid: Bool {
        required.allSatisfy { CurrencyMath.parseRate(inputs[$0] ?? "") != nil }
    }

    var body: some View {
        Form {
            Section("基准货币切换") {
                HStack { Text("当前基准"); Spacer(); Text(currentBase).monospaced().bold() }
                HStack { Text("新基准"); Spacer(); Text(newBase).monospaced().bold() }
            }
            Section {
                if required.isEmpty {
                    Text("没有需要为其他币种补充汇率的历史账单。")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    ForEach(required, id: \.self) { code in
                        HStack(spacing: 6) {
                            Text(L10n.localized("1 \(code) ="))
                            TextField("0", text: Binding(
                                get: { inputs[code] ?? "" },
                                set: { inputs[code] = $0 }
                            ))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("currency.migrate.rate.\(code)")
                            Text(newBase)
                        }
                    }
                }
            } header: {
                Text("需要补充的汇率")
            } footer: {
                Text("缺少有效汇率时会阻止切换。请输入 1 单位原币等于多少新基准货币；切换前会再次确认。")
            }
            Section {
                Button("确认切换基准货币") { showConfirmation = true }
                    .fontWeight(.semibold)
                    .disabled(!loaded || !allRatesValid)
                    .accessibilityIdentifier("currency.migrate.confirm")
                if let errorMessage {
                    Text(L10n.localized(errorMessage))
                        .font(.footnote).foregroundStyle(.red)
                }
            } footer: {
                Text("原始金额、原始货币和分类不变。历史账单按上述汇率重新计算基准金额；旧基准金额与汇率会保留在汇率历史中。")
            }
        }
        .navigationTitle("切换基准货币")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
                    .accessibilityIdentifier("currency.migrate.cancel")
            }
        }
        .task { load() }
        .alert("确认切换基准货币？", isPresented: $showConfirmation) {
            Button("确认切换", role: .destructive) { migrate() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将按上述汇率重新计算历史账单的基准金额。原始金额与币种保持不变，旧汇率快照会写入历史记录。")
        }
    }

    private func load() {
        guard !loaded else { return }
        do {
            required = try app.currencyMigration.requiredCurrencies(to: newBase)
            let existing = try app.exchangeRates.fetchAll(baseCurrency: newBase)
            var existingByCode: [String: String] = [:]
            for record in existing { existingByCode[record.currency] = record.rate }
            for code in required { inputs[code] = existingByCode[code] ?? "" }
            loaded = true
        } catch {
            errorMessage = error.localizedDescription
            loaded = true
        }
    }

    private func migrate() {
        do {
            _ = try app.currencyMigration.changeBase(to: newBase, rates: inputs)
            app.dataDidChange()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

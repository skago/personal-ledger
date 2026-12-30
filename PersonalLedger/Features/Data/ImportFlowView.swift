import SwiftUI

struct ImportFlowView: View {
    enum Step {
        case mapping, review, result
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Binding private var completion: String?
    let table: TabularFile

    @State private var mapping: ImportColumnMapping
    @State private var overrides: [String: ImportCategoryChoice] = [:]
    @State private var analysis: ImportAnalysis?
    @State private var step: Step = .mapping
    @State private var duplicateDecisions: [Int: Bool] = [:]
    @State private var excludeInvalid = false
    @State private var defaultCurrency: String = ""
    @State private var defaultCurrencyConfirmed = false
    @State private var showSafetyBackups = false
    @State private var resultDataVersion = 0
    @State private var report: ImportReport?
    @State private var allCategories: [CategoryRecord] = []
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var isAnalyzing = false

    init(table: TabularFile, completion: Binding<String?>) {
        _completion = completion
        self.table = table
        _mapping = State(initialValue: ImportColumnMapping.guessed(headers: table.headers))
    }

    var body: some View {
        Group {
            switch step {
            case .mapping:
                mappingView
            case .review:
                if let analysis { reviewView(analysis) } else { LoadingStateView() }
            case .result:
                if let report { resultView(report) } else { LoadingStateView() }
            }
        }
        .navigationTitle(L10n.localized(navigationTitle))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled(isWorking)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { leadingToolbar }
        }
        .task(id: app.dataVersion) {
            allCategories = (try? app.categories.fetchAll()) ?? allCategories
            if defaultCurrency.isEmpty { defaultCurrency = app.appSettings.currency }
        }
        .onChange(of: mapping.currency) { _, _ in defaultCurrencyConfirmed = false }
        .alert("操作未完成", isPresented: errorBinding) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
        .sheet(isPresented: $showSafetyBackups, onDismiss: {
            if app.dataVersion != resultDataVersion {
                completion = nil
                dismiss()
            }
        }) {
            NavigationStack { SafetyBackupListView() }
        }
    }

    private var navigationTitle: String {
        switch step {
        case .mapping: "映射字段"
        case .review: "检查导入"
        case .result: "导入完成"
        }
    }

    @ViewBuilder
    private var leadingToolbar: some View {
        switch step {
        case .mapping:
            Button("取消") { dismiss() }
        case .review:
            Button("上一步") {
                overrides = [:]
                analysis = nil
                duplicateDecisions = [:]
                excludeInvalid = false
                step = .mapping
            }
            .accessibilityIdentifier("import.back")
        case .result:
            EmptyView()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    // MARK: - Mapping

    private var mappingView: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 10) {
                        Image(systemName: "tablecells")
                            .font(.title3)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(table.fileName)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                            Text(L10n.localized("\(table.format.title) · \(table.headers.count) 列 · \(table.rows.count) 条记录"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(L10n.localized("已根据表头自动识别 \(mapping.mappedColumns.count) 个字段。请检查每一列对应的账本字段；带 * 的是必填项。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }

            Section {
                ForEach(ImportField.allCases) { field in
                    VStack(alignment: .leading, spacing: 3) {
                        fieldPicker(field)
                        if let sample = sampleValue(for: field) {
                            Text(L10n.localized("示例：\(sample)"))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("字段映射")
            } footer: {
                Text("金额按原始币种的实际小数位解析；日期支持 2026-12-14、2026/12/14 等常见格式。无法识别的值不会被悄悄猜成另一个字段。")
            }

            if mapping.currency == nil {
                Section {
                    Picker("默认币种", selection: $defaultCurrency) {
                        ForEach(CurrencyCatalog.allCodes, id: \.self) { code in
                            Text(L10n.localized("\(code) · \(CurrencyCatalog.name(for: code))")).tag(code)
                        }
                    }
                    .accessibilityIdentifier("import.defaultCurrency")
                    Toggle("我确认：没有币种列，以上记录都按这个币种导入", isOn: $defaultCurrencyConfirmed)
                        .accessibilityIdentifier("import.defaultCurrency.confirm")
                } header: {
                    Text("没有识别到币种列")
                } footer: {
                    Text("请明确确认默认币种后再检查数据。每一行仍会按该币种的小数位验证金额；不会静默猜测。若文件其实有币种列，请先在上面映射「原始币种」。")
                }
            }

            Section("你还可以在下一步") {
                Text("检查异常记录、重复与冲突、分类映射、将新建的分类与标签以及数据预览。正式写入前不会改动账本。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack {
                Button {
                    proceedToReview()
                } label: {
                    HStack(spacing: 8) {
                        if isAnalyzing {
                            ProgressView().tint(.white)
                            Text("正在检查数据…").font(.headline)
                        } else {
                            Text("下一步：检查数据").font(.headline)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isAnalyzing)
                .accessibilityIdentifier("import.next")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    private func binding(for field: ImportField) -> Binding<String?> {
        Binding(get: { mapping.column(for: field) },
                set: { mapping.setColumn($0, for: field) })
    }

    private func fieldPicker(_ field: ImportField) -> some View {
        Picker(selection: binding(for: field)) {
            Text("未映射").tag(String?.none)
            ForEach(table.headers, id: \.self) { header in
                Text(header).tag(Optional(header))
            }
        } label: {
            HStack(spacing: 4) {
                Text(L10n.localized(field.title))
                if field.isRequired {
                    Text("*").foregroundStyle(.red)
                }
            }
        }
        .accessibilityIdentifier("import.mapping.\(field.rawValue)")
    }

    private func sampleValue(for field: ImportField) -> String? {
        guard let column = mapping.column(for: field),
              let index = table.headers.firstIndex(of: column),
              let row = table.rows.first, index < row.count else { return nil }
        let value = CSVCodec.restoreSpreadsheetText(row[index]).trimmed
        return value.isEmpty ? nil : value
    }

    private func proceedToReview() {
        guard !isAnalyzing else { return }
        if mapping.currency == nil {
            guard defaultCurrencyConfirmed else {
                errorMessage = "请先确认：文件没有币种列时，按哪个默认币种导入。"
                return
            }
        }
        isAnalyzing = true
        let service = app.importer
        let capturedTable = table
        let capturedMapping = mapping
        let capturedChoices = overrides
        let fallback: String? = capturedMapping.currency == nil ? defaultCurrency : nil
        Task { @MainActor in
            await Task.yield()
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try service.analyze(table: capturedTable, mapping: capturedMapping,
                                        categoryChoices: capturedChoices,
                                        defaultCurrency: fallback)
                }.value
                // Ignore a stale result if the user changed the mapping while
                // the background parse was running.
                guard capturedMapping == mapping else { isAnalyzing = false; return }
                analysis = result
                excludeInvalid = false
                duplicateDecisions = [:]
                step = .review
            } catch {
                errorMessage = error.localizedDescription
            }
            isAnalyzing = false
        }
    }

    // MARK: - Review

    private func reviewView(_ analysis: ImportAnalysis) -> some View {
        List {
            Section {
                VStack(spacing: 9) {
                    HStack(spacing: 0) {
                        importMetric("总记录", analysis.totalRowCount, .primary)
                        Divider().frame(height: 34)
                        importMetric("有效", analysis.validCount, .primary)
                        Divider().frame(height: 34)
                        importMetric("异常", analysis.invalidCount, analysis.invalidCount > 0 ? Color.red : Color.gray)
                    }
                    Divider()
                    HStack(spacing: 0) {
                        importMetric("确定重复", analysis.certainDuplicateCount, .orange)
                        Divider().frame(height: 34)
                        importMetric("疑似重复", analysis.possibleDuplicateCount, .orange)
                        Divider().frame(height: 34)
                        importMetric("冲突", analysis.conflictCount, analysis.conflictCount > 0 ? Color.red : Color.gray)
                        Divider().frame(height: 34)
                        importMetric("未换算", analysis.unconvertedCount, analysis.unconvertedCount > 0 ? Color.orange : Color.gray)
                    }
                }
                .padding(.vertical, 6)
                if analysis.unconvertedCount > 0 {
                    Text(L10n.localized("其中 \(analysis.unconvertedCount) 条外币账单未换算：保留原币金额，不计入基准货币合计。"))
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } footer: {
                Text("此预览不会改动账本。只有点击底部「确认并导入」后才会先生成安全副本，再在单个事务中写入；失败会整体回滚。")
            }

            Section("导入设置") {
                if analysis.certainDuplicateCount > 0 {
                    Label(L10n.localized("将自动跳过 \(analysis.certainDuplicateCount) 条确定重复（相同记录 ID 且内容一致）"), systemImage: "checkmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if analysis.possibleDuplicateCount > 0 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("疑似重复：默认导入，可在下方逐笔切换")
                        Text("仅日期、类型、金额、币种、分类、商户和备注相同，不能证明是同一笔。来源记录 ID 相同也无法确认来源身份，只作疑似提示。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                }
                if analysis.conflictCount > 0 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("记录 ID 冲突：默认不导入，可在下方逐笔选择保留")
                        Text("相同内部记录 ID 但关键内容不一致。选择保留会分配新的内部 ID，不覆盖已有账单；不会静默跳过或覆盖。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
                if analysis.duplicateCount == 0 {
                    Label("未发现重复记录", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                if analysis.invalidCount > 0 {
                    Toggle(isOn: $excludeInvalid) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.localized("确认排除 \(analysis.invalidCount) 条异常记录并继续"))
                            Text("异常记录不会写入账本；你也可以返回上一步修正字段映射，或修改源文件后重新选择。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("import.excludeInvalid")
                }
            }

            if !analysis.issues.isEmpty {
                Section {
                    ForEach(Array(analysis.issues.prefix(8))) { issue in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(L10n.localized("第 \(issue.rowNumber) 条"))
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text(issue.field.map { "\($0) · \(issue.kind)" } ?? issue.kind)
                                    .font(.caption2)
                                    .foregroundStyle(.red)
                            }
                            Text(issueMessage(issue))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 2)
                    }
                    if analysis.issues.count > 8 {
                        Text(L10n.localized("另有 \(analysis.issues.count - 8) 条异常未在此展开；它们同样不会写入账本。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(L10n.localized("异常记录（\(analysis.invalidCount)）"))
                } footer: {
                    Text("异常记录按原因统计：日期、金额、收支类型或暂不支持的业务类型。支持范围仅包括收入与支出。")
                }
            }

            if analysis.duplicateCount > 0 {
                Section {
                    ForEach(Array(analysis.validRows.filter(\.isDuplicate))) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            duplicateRow(row)
                            if row.isCertainDuplicate {
                                Text("内容一致的确定重复：将自动跳过")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Toggle(isOn: includeBinding(for: row)) {
                                    Text(row.isConflict ? "保留为新增记录（使用新内部 ID）" : "导入这一笔")
                                        .font(.caption)
                                }
                                .tint(row.isConflict ? .orange : Color.accentColor)
                                .accessibilityIdentifier("import.duplicate.include.\(row.rowNumber)")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text(L10n.localized("重复与冲突（确定 \(analysis.certainDuplicateCount) · 疑似 \(analysis.possibleDuplicateCount) · 冲突 \(analysis.conflictCount)）"))
                } footer: {
                    Text("确定重复（相同内部记录 ID 且内容一致）自动跳过。疑似重复默认导入；冲突默认不导入，选择保留会使用新的内部 ID，不覆盖已有账单。所有重复与冲突记录均在列表中，可逐笔选择。")
                }
            }

            Section {
                ForEach(analysis.prompts) { prompt in
                    categoryPromptRow(prompt)
                }
            } header: {
                Text("分类映射")
            } footer: {
                Text("默认自动匹配同名有效分类；无法匹配或你选择新建时会按下方的当前结果处理。同名冲突时回退到系统「待分类」并在结果中说明。")
            }

            Section {
                if analysis.newTagNames.isEmpty {
                    Text("没有需要新建的标签。").foregroundStyle(.secondary)
                } else {
                    Text(L10n.localized("将新建 \(analysis.newTagNames.count) 个标签：\(analysis.newTagNames.joined(separator: "、"))"))
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if analysis.newCategoryCount > 0 {
                    Text(L10n.localized("将新建 \(analysis.newCategoryCount) 个分类。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("标签与分类计划")
            }

            Section {
                ForEach(Array(analysis.validRows.prefix(5))) { row in
                    candidateRow(row)
                }
                if analysis.validRows.count > 5 {
                    Text(L10n.localized("仅预览前 5 条，共 \(analysis.validRows.count) 条有效记录。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("数据预览")
            }

            Section {
                Text("CSV 是可读的账单迁移格式，不是完整应用备份。会迁移日期、收支方向、原始金额与币种、基准金额与汇率快照、换算状态、两级分类、标签、商户、备注、记录 ID 与来源记录 ID。")
                Text("不会带入：创建 / 更新时间、汇率来源与记录时间、历史导入批次、分类与标签的颜色 / 图标 / 排序、常用分类 / 商户 / 旧版模板、应用设置、自动备份设置、范围备份和安全副本。CSV 中不存在的字段不会伪装成已迁移；需要完整账本请改用 JSON / .plbackup。")
                    .foregroundStyle(.secondary)
            } header: {
                Text("CSV 不包含的内容")
            }
        }
        .ledgerGroupedList()
        .safeAreaInset(edge: .bottom) {
            confirmBar(analysis)
        }
    }

    private func importMetric(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(L10n.localized("\(value)"))
                .font(.headline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(L10n.localized(title)).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func issueMessage(_ issue: ImportIssue) -> String {
        guard let raw = issue.rawValue?.nilIfBlank else { return issue.message }
        return issue.message + "（原值：\(raw)）"
    }

    private func duplicateRow(_ row: ImportCandidate) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.localized("第 \(row.rowNumber) 条 · \(row.transactionDate) · \(row.categoryPathLabel)"))
                    .font(.footnote)
                    .lineLimit(1)
                Text(L10n.localized("\(row.isCertainDuplicate ? "确定重复" : "疑似重复") · \(row.duplicateReason ?? "")"))
                    .font(.caption2)
                    .foregroundStyle(row.isCertainDuplicate ? .red : .orange)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            MoneyText(minor: row.amountMinor, type: row.type, style: .compact,
                      font: .footnote, weight: .semibold, currencyCode: row.originalCurrency)
        }
    }

    private func candidateRow(_ row: ImportCandidate) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(row.transactionDate)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(row.type.title)
                    .font(.caption2)
                    .foregroundStyle(row.type.tint)
                Spacer()
                MoneyText(minor: row.amountMinor, type: row.type, style: .compact,
                          font: .subheadline, weight: .semibold, currencyCode: row.originalCurrency)
            }
            Text(candidateSubtitle(row))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if row.isDuplicate {
                Text(row.isCertainDuplicate ? "确定重复" : "疑似重复")
                    .font(.caption2)
                    .foregroundStyle(row.isCertainDuplicate ? .red : .orange)
            }
        }
        .padding(.vertical, 1)
    }

    private func candidateSubtitle(_ row: ImportCandidate) -> String {
        var parts: [String] = [row.categoryPathLabel, "币种 \(row.originalCurrency)"]
        if row.conversionStatus == "unconverted" {
            parts.append("未换算（不计入基准合计）")
        } else if let base = row.baseAmountMinor {
            parts.append("≈ \(Money.plain(base, currencyCode: row.baseCurrency))")
        }
        if let merchant = row.merchant { parts.append(merchant) }
        if let note = row.note { parts.append(note) }
        if !row.tagNames.isEmpty { parts.append(row.tagNames.map { "#\($0)" }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }

    private func categoryPromptRow(_ prompt: ImportCategoryPrompt) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(prompt.displayName)
                    .font(.subheadline.weight(.medium))
                Text(L10n.localized("\(prompt.count) 条 · 当前结果：\(prompt.resolutionLabel)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            if prompt.canCustomize {
                Menu {
                    Button { choose(.auto, for: prompt) } label: {
                        choiceLabel("自动匹配", selected: prompt.choice == .auto)
                    }
                    Button { choose(.create, for: prompt) } label: {
                        choiceLabel("新建同名分类", selected: prompt.choice == .create)
                    }
                    Button { choose(.uncategorized, for: prompt) } label: {
                        choiceLabel("使用系统「待分类」", selected: prompt.choice == .uncategorized)
                    }
                    if !existingTargets(for: prompt).isEmpty {
                        Divider()
                        ForEach(existingTargets(for: prompt)) { category in
                            Button {
                                choose(.existing(category.id), for: prompt)
                            } label: {
                                choiceLabel(existingLabel(category), selected: prompt.choice == .existing(category.id))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("更改")
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }
                    .font(.caption.weight(.medium))
                    .padding(.vertical, 6)
                    .frame(minHeight: 32)
                }
                .accessibilityIdentifier("import.prompt.\(stablePromptID(prompt.key))")
            }
        }
        .padding(.vertical, 2)
    }

    private func choiceLabel(_ title: String, selected: Bool) -> some View {
        let localized = L10n.localized(title)
        return Group {
            if selected { Label(localized, systemImage: "checkmark") } else { Text(localized) }
        }
    }

    private func stablePromptID(_ key: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        return String(hash, radix: 16)
    }

    private func existingTargets(for prompt: ImportCategoryPrompt) -> [CategoryRecord] {
        let parentIds = Set(allCategories.compactMap(\.parentId))
        return allCategories.filter { category in
            guard category.type == prompt.type, category.isActive,
                  !category.isSystem, !parentIds.contains(category.id) else { return false }
            if let parentId = category.parentId {
                return allCategories.first(where: { $0.id == parentId })?.isActive == true
            }
            return true
        }.sorted {
            if $0.parentId == nil && $1.parentId != nil { return true }
            if $0.parentId != nil && $1.parentId == nil { return false }
            return ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name)
        }
    }

    private func existingLabel(_ category: CategoryRecord) -> String {
        if let parentId = category.parentId,
           let parent = allCategories.first(where: { $0.id == parentId }) {
            return "\(parent.displayName) / \(category.displayName)"
        }
        return category.displayName
    }

    private func choose(_ choice: ImportCategoryChoice, for prompt: ImportCategoryPrompt) {
        guard !isAnalyzing else { return }
        var updated = overrides
        updated[prompt.key] = choice
        overrides = updated
        isAnalyzing = true
        let service = app.importer
        let capturedTable = table
        let capturedMapping = mapping
        let fallback: String? = capturedMapping.currency == nil ? defaultCurrency : nil
        Task { @MainActor in
            await Task.yield()
            do {
                let refreshed = try await Task.detached(priority: .userInitiated) {
                    try service.analyze(table: capturedTable, mapping: capturedMapping,
                                        categoryChoices: updated, defaultCurrency: fallback)
                }.value
                analysis = refreshed
            } catch {
                errorMessage = error.localizedDescription
            }
            isAnalyzing = false
        }
    }

    private func includeBinding(for row: ImportCandidate) -> Binding<Bool> {
        Binding(
            get: { duplicateDecisions[row.rowNumber] ?? !row.isConflict },
            set: { duplicateDecisions[row.rowNumber] = $0 }
        )
    }

    private func resolvedRowDecisions(_ analysis: ImportAnalysis) -> [Int: Bool] {
        Dictionary(uniqueKeysWithValues: analysis.validRows
            .filter { $0.isDuplicate && !$0.isCertainDuplicate }
            .map { row in
                (row.rowNumber, duplicateDecisions[row.rowNumber] ?? !row.isConflict)
            })
    }

    private func importableCount(_ analysis: ImportAnalysis) -> Int {
        analysis.importableCount(skippingPossibleDuplicates: false,
                                 rowDecisions: resolvedRowDecisions(analysis))
    }

    private func confirmBar(_ analysis: ImportAnalysis) -> some View {
        let count = importableCount(analysis)
        let blockedByInvalid = analysis.invalidCount > 0 && !excludeInvalid
        return VStack(spacing: 7) {
            if blockedByInvalid {
                Label(L10n.localized("请先勾选「确认排除 \(analysis.invalidCount) 条异常记录并继续」"), systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                execute(analysis)
            } label: {
                HStack(spacing: 8) {
                    if isWorking || isAnalyzing { ProgressView().tint(.white) }
                    if isWorking {
                        Text("正在写入…").font(.headline)
                    } else if isAnalyzing {
                        Text("正在重新检查…").font(.headline)
                    } else {
                        Text(L10n.localized("确认并导入 \(count) 条")).font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isWorking || isAnalyzing || count == 0 || blockedByInvalid)
            .accessibilityIdentifier("import.confirm")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func execute(_ analysis: ImportAnalysis) {
        guard !isWorking else { return }
        isWorking = true
        let service = app.importer
        let decisions = resolvedRowDecisions(analysis)
        let exclude = excludeInvalid
        Task { @MainActor in
            await Task.yield()
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try service.execute(analysis, skippingPossibleDuplicates: false,
                                        excludingInvalid: exclude, rowDecisions: decisions)
                }.value
                CategoryDisplay.updateDisambiguation((try? await app.categories.fetchAllAsync()) ?? [])
                app.dataDidChange()
                resultDataVersion = app.dataVersion
                report = result
                completion = "导入 \(result.importedCount) 笔"
                withAnimation { step = .result }
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    // MARK: - Result

    private func resultView(_ report: ImportReport) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Color.ledgerIncome)
                    .accessibilityHidden(true)
                Text("导入完成")
                    .font(.title2.bold())
                Text(L10n.localized("已从「\(report.fileName)」导入 \(report.importedCount) 笔账单。首页、搜索和统计已刷新。"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    resultRow("成功导入", "\(report.importedCount) 笔")
                    Divider()
                    resultRow("跳过确定重复", "\(report.skippedCertainDuplicateCount) 条")
                    Divider()
                    resultRow("跳过疑似重复", "\(report.skippedPossibleDuplicateCount) 条")
                    if report.skippedConflictDuplicateCount > 0 {
                        Divider()
                        resultRow("跳过冲突记录", "\(report.skippedConflictDuplicateCount) 条")
                    }
                    Divider()
                    resultRow("排除异常记录", "\(report.invalidCount) 条")
                    Divider()
                    resultRow("新建分类", "\(report.createdCategoryCount) 个")
                    Divider()
                    resultRow("新建标签", "\(report.createdTagCount) 个")
                }
                .padding(.horizontal, 14)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                if let safety = report.safetyBackupURL {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("导入前已创建安全副本", systemImage: "checkmark.shield")
                            .font(.subheadline.weight(.medium))
                        Text(safety.lastPathComponent)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text("如果导入结果不符合预期，可使用导入前的这份安全副本回滚。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            showSafetyBackups = true
                        } label: {
                            Label("查看安全副本 / 回滚…", systemImage: "arrow.counterclockwise")
                        }
                        .accessibilityIdentifier("import.safetyBackups")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(uiColor: .tertiarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if report.invalidCount > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(L10n.localized("\(report.invalidCount) 条异常记录未导入"), systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.orange)
                        ForEach(Array(report.issues.prefix(5))) { issue in
                            Text(L10n.localized("第 \(issue.rowNumber) 条 · \(issue.kind)"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if report.issues.count > 5 {
                            Text("其余异常未展开。请修正源文件后再次导入。")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text("导入批次已记录，便于日后追溯来源。")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("import.done")
            }
            .padding(22)
        }
        .background(Color.ledgerCanvas)
    }

    private func resultRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(L10n.localized(title)).foregroundStyle(.secondary)
            Spacer()
            Text(L10n.localized(value)).fontWeight(.semibold).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.vertical, 12)
    }
}

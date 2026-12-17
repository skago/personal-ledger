import SwiftUI

struct ImportFlowView: View {
    enum Step {
        case mapping, review, result
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let table: TabularFile

    @State private var mapping: ImportColumnMapping
    @State private var overrides: [String: ImportCategoryChoice] = [:]
    @State private var analysis: ImportAnalysis?
    @State private var step: Step = .mapping
    @State private var skipDuplicates = true
    @State private var excludeInvalid = false
    @State private var report: ImportReport?
    @State private var allCategories: [CategoryRecord] = []
    @State private var errorMessage: String?
    @State private var isWorking = false

    init(table: TabularFile) {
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
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { leadingToolbar }
        }
        .task(id: app.dataVersion) {
            allCategories = (try? app.categories.fetchAll()) ?? allCategories
        }
        .alert("操作未完成", isPresented: errorBinding) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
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
                skipDuplicates = true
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
                            Text("\(table.format.title) · \(table.headers.count) 列 · \(table.rows.count) 条记录")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("已根据表头自动识别 \(mapping.mappedColumns.count) 个字段。请检查每一列对应的账本字段；带 * 的是必填项。")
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
                            Text("示例：\(sample)")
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
                Text("金额可带 ¥ 或千分位；日期支持 2026-12-14、2026/12/14 等常见格式。无法识别的值不会被悄悄猜成另一个字段。")
            }

            Section("你还可以在下一步") {
                Text("检查异常记录、疑似重复、分类映射、将新建的分类与标签以及数据预览。正式写入前不会改动账本。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack {
                Button {
                    proceedToReview()
                } label: {
                    Text("下一步：检查数据")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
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
                Text(field.title)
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
        let value = row[index].trimmed
        return value.isEmpty ? nil : value
    }

    private func proceedToReview() {
        do {
            let result = try app.importer.analyze(table: table, mapping: mapping,
                                                  categoryChoices: overrides)
            analysis = result
            excludeInvalid = false
            skipDuplicates = true
            step = .review
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Review

    private func reviewView(_ analysis: ImportAnalysis) -> some View {
        List {
            Section {
                HStack(spacing: 0) {
                    importMetric("总记录", analysis.totalRowCount, .primary)
                    Divider().frame(height: 34)
                    importMetric("有效", analysis.validCount, .primary)
                    Divider().frame(height: 34)
                    importMetric("疑似重复", analysis.duplicateCount, .orange)
                    Divider().frame(height: 34)
                    importMetric("异常", analysis.invalidCount, analysis.invalidCount > 0 ? Color.red : Color.gray)
                }
                .padding(.vertical, 6)
            } footer: {
                Text("此预览不会改动账本。只有点击底部「确认并导入」后才会在单个事务中写入；失败会整体回滚。")
            }

            Section("导入设置") {
                if analysis.duplicateCount > 0 {
                    Toggle(isOn: $skipDuplicates) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("跳过疑似重复记录")
                            Text("关闭后将把 \(analysis.duplicateCount) 条疑似重复也照常导入。疑似重复只作提示，不自动删除。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("import.skipDuplicates")
                } else {
                    Label("未发现疑似重复记录", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
                if analysis.invalidCount > 0 {
                    Toggle(isOn: $excludeInvalid) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("确认排除 \(analysis.invalidCount) 条异常记录并继续")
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
                                Text("第 \(issue.rowNumber) 条")
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text(issue.kind)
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
                        Text("另有 \(analysis.issues.count - 8) 条异常未在此展开；它们同样不会写入账本。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("异常记录（\(analysis.invalidCount)）")
                } footer: {
                    Text("异常记录按原因统计：日期、金额、收支类型或暂不支持的业务类型。支持范围仅包括收入与支出。")
                }
            }

            if analysis.duplicateCount > 0 {
                Section {
                    ForEach(Array(analysis.validRows.filter(\.isDuplicate).prefix(5))) { row in
                        duplicateRow(row)
                    }
                    if analysis.duplicateCount > 5 {
                        Text("另有 \(analysis.duplicateCount - 5) 条疑似重复未展开。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("疑似重复记录（\(analysis.duplicateCount)）")
                } footer: {
                    Text("优先使用来源记录 ID；没有来源 ID 时，以日期、类型、金额、分类、商户、备注生成疑似指纹。任何重复都不会被静默丢弃。")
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
                    Text("将新建 \(analysis.newTagNames.count) 个标签：\(analysis.newTagNames.joined(separator: "、"))")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if analysis.newCategoryCount > 0 {
                    Text("将新建 \(analysis.newCategoryCount) 个分类。")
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
                    Text("仅预览前 5 条，共 \(analysis.validRows.count) 条有效记录。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("数据预览")
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaInset(edge: .bottom) {
            confirmBar(analysis)
        }
    }

    private func importMetric(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(value)")
                .font(.headline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(.secondary)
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
                Text("第 \(row.rowNumber) 条 · \(row.transactionDate) · \(row.categoryPathLabel)")
                    .font(.footnote)
                    .lineLimit(1)
                Text(row.duplicateReason ?? "疑似重复")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            MoneyText(minor: row.amountMinor, type: row.type, style: .compact,
                      font: .footnote, weight: .semibold)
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
                          font: .subheadline, weight: .semibold)
            }
            Text(candidateSubtitle(row))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if row.isDuplicate {
                Text("疑似重复").font(.caption2).foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 1)
    }

    private func candidateSubtitle(_ row: ImportCandidate) -> String {
        var parts: [String] = [row.categoryPathLabel]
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
                Text("\(prompt.count) 条 · 当前结果：\(prompt.resolutionLabel)")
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

    @ViewBuilder
    private func choiceLabel(_ title: String, selected: Bool) -> some View {
        if selected { Label(title, systemImage: "checkmark") } else { Text(title) }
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
            return "\(parent.name) / \(category.name)"
        }
        return category.name
    }

    private func choose(_ choice: ImportCategoryChoice, for prompt: ImportCategoryPrompt) {
        var updated = overrides
        updated[prompt.key] = choice
        overrides = updated
        do {
            let refreshed = try app.importer.analyze(table: table, mapping: mapping,
                                                     categoryChoices: updated)
            analysis = refreshed
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmBar(_ analysis: ImportAnalysis) -> some View {
        let count = analysis.importableCount(skippingDuplicates: skipDuplicates)
        let blockedByInvalid = analysis.invalidCount > 0 && !excludeInvalid
        return VStack(spacing: 7) {
            if blockedByInvalid {
                Label("请先勾选「确认排除 \(analysis.invalidCount) 条异常记录并继续」", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                execute(analysis)
            } label: {
                HStack(spacing: 8) {
                    if isWorking { ProgressView().tint(.white) }
                    Text(isWorking ? "正在写入…" : "确认并导入 \(count) 条")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isWorking || count == 0 || blockedByInvalid)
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
        let skip = skipDuplicates
        let exclude = excludeInvalid
        Task { @MainActor in
            await Task.yield()
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try service.execute(analysis, skippingDuplicates: skip, excludingInvalid: exclude)
                }.value
                app.dataDidChange()
                report = result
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
                Text("已从「\(report.fileName)」导入 \(report.importedCount) 笔账单。首页、搜索和统计已刷新。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    resultRow("成功导入", "\(report.importedCount) 笔")
                    Divider()
                    resultRow("跳过疑似重复", "\(report.skippedDuplicateCount) 条")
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

                if report.invalidCount > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("\(report.invalidCount) 条异常记录未导入", systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.orange)
                        ForEach(Array(report.issues.prefix(5))) { issue in
                            Text("第 \(issue.rowNumber) 条 · \(issue.kind)")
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
        .background(Color(uiColor: .systemBackground))
    }

    private func resultRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.vertical, 12)
    }
}

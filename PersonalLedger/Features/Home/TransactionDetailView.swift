import SwiftUI

struct TransactionDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    let transactionId: String

    @State private var detail: TransactionDetails?
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var showDeleteConfirmation = false

    var body: some View {
        Group {
            if loading {
                LoadingStateView(label: "正在读取账单…")
            } else if let detail {
                detailContent(detail)
            } else {
                ErrorStateView(message: errorMessage ?? "这笔账单不存在，可能已被删除。") { load() }
            }
        }
        .navigationTitle("账单详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if detail != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") {
                        router.pushInCurrentTab(.edit(transactionId))
                    }
                    .accessibilityIdentifier("detail.edit")
                }
            }
        }
        .task(id: app.dataVersion) { load() }
        .alert("删除这笔账单？", isPresented: $showDeleteConfirmation) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { deleteTransaction() }
        } message: {
            Text("删除后将从收支记录及相关统计中移除。")
        }
    }

    private func detailContent(_ detail: TransactionDetails) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    CategoryIcon(category: detail.category, size: 64)
                    VStack(spacing: 3) {
                        Text(categoryPath(detail))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(detail.transaction.type.title)
                            .font(.caption)
                            .foregroundStyle(detail.transaction.type.tint)
                    }
                    MoneyText(
                        minor: detail.transaction.amountMinor,
                        type: detail.transaction.type,
                        style: .signedCurrency,
                        font: .largeTitle,
                        weight: .bold,
                        currencyCode: detail.transaction.effectiveOriginalCurrency
                    )
                    .padding(.top, 4)
                    if detail.transaction.effectiveOriginalCurrency != detail.transaction.effectiveBaseCurrency {
                        if let base = detail.transaction.statisticalBaseMinor {
                            Text("≈ \(Money.currency(base, currencyCode: detail.transaction.effectiveBaseCurrency))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("detail.baseAmount")
                        } else {
                            Text("未换算（尚未计入合计）")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)
                                .accessibilityIdentifier("detail.unconverted")
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

                VStack(spacing: 0) {
                    detailRow(icon: "calendar", title: "日期") {
                        Text(dateTitle(detail.transaction.transactionDate))
                    }
                    Divider().padding(.leading, 40)
                    detailRow(icon: "square.grid.2x2", title: "分类") {
                        Text(categoryPath(detail))
                    }
                    Divider().padding(.leading, 40)
                    if detail.transaction.effectiveOriginalCurrency != detail.transaction.effectiveBaseCurrency {
                        Divider().padding(.leading, 40)
                        detailRow(icon: "banknote", title: "交易货币") {
                            Text(detail.transaction.effectiveOriginalCurrency)
                        }
                        Divider().padding(.leading, 40)
                        detailRow(icon: "equal.circle", title: "基准货币") {
                            Text(detail.transaction.effectiveBaseCurrency)
                        }
                        Divider().padding(.leading, 40)
                        detailRow(icon: "arrow.left.arrow.right", title: "换算金额") {
                            if let base = detail.transaction.statisticalBaseMinor {
                                Text(Money.currency(base, currencyCode: detail.transaction.effectiveBaseCurrency))
                            } else {
                                Text("未换算").foregroundStyle(.orange)
                            }
                        }
                        Divider().padding(.leading, 40)
                        detailRow(icon: "percent", title: "交易汇率") {
                            if let rate = detail.transaction.exchangeRate {
                                Text("1 \(detail.transaction.effectiveOriginalCurrency) = \(rate) \(detail.transaction.effectiveBaseCurrency)")
                            } else {
                                Text("未设置").foregroundStyle(.orange)
                            }
                        }
                        Divider().padding(.leading, 40)
                        detailRow(icon: "info.circle", title: "汇率来源") {
                            Text(detail.transaction.rateSourceLabel)
                        }
                        if let recorded = detail.transaction.rateRecordedAt {
                            Divider().padding(.leading, 40)
                            detailRow(icon: "clock", title: "汇率记录时间") {
                                Text(DateDisplay.timestamp(recorded)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    detailRow(icon: "tag", title: "标签") {
                        if detail.tags.isEmpty {
                            Text("未添加").foregroundStyle(.secondary)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 6, alignment: .leading)],
                                      alignment: .leading, spacing: 6) {
                                ForEach(detail.tags) { tag in TagChip(tag: tag) }
                            }
                            .frame(maxWidth: 210, alignment: .trailing)
                        }
                    }
                    Divider().padding(.leading, 40)
                    detailRow(icon: "storefront", title: "商户 / 对象") {
                        Text(detail.transaction.merchant?.nilIfBlank ?? "未填写")
                            .foregroundStyle(detail.transaction.merchant?.nilIfBlank == nil ? .secondary : .primary)
                    }
                    Divider().padding(.leading, 40)
                    detailRow(icon: "text.alignleft", title: "备注", alignTop: true) {
                        Text(detail.transaction.note?.nilIfBlank ?? "未填写")
                            .foregroundStyle(detail.transaction.note?.nilIfBlank == nil ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Divider().padding(.leading, 40)
                    detailRow(icon: "clock", title: "创建时间") {
                        Text(DateDisplay.timestamp(detail.transaction.createdAt))
                            .foregroundStyle(.secondary)
                    }
                    Divider().padding(.leading, 40)
                    detailRow(icon: "clock.arrow.circlepath", title: "最后修改") {
                        Text(DateDisplay.timestamp(detail.transaction.updatedAt))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(spacing: 12) {
                    Button {
                        router.pushInCurrentTab(.edit(transactionId))
                    } label: {
                        Label("编辑账单", systemImage: "pencil")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("detail.editBottom")
                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Label("删除账单", systemImage: "trash")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("detail.delete")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color(uiColor: .systemBackground))
    }

    private func detailRow<Content: View>(
        icon: String, title: String, alignTop: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: alignTop ? .top : .center, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .padding(.top, alignTop ? 2 : 0)
                .accessibilityHidden(true)
            Text(L10n.localized(title))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            content()
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 13)
    }

    private func categoryPath(_ detail: TransactionDetails) -> String {
        if let parent = detail.parentCategoryName {
            return "\(parent) / \(detail.category.name)"
        }
        return detail.category.name
    }

    private func dateTitle(_ dateString: String) -> String {
        guard let date = DateOnly(string: dateString) else { return dateString }
        return DateDisplay.fullDayTitle(date)
    }

    private func load() {
        do {
            detail = try app.transactions.fetch(id: transactionId)
            if detail == nil {
                errorMessage = "这笔账单不存在，可能已被删除。"
            } else {
                errorMessage = nil
            }
            loading = false
        } catch {
            if detail == nil { errorMessage = error.localizedDescription }
            loading = false
        }
    }

    private func deleteTransaction() {
        do {
            try app.transactions.delete(id: transactionId)
            app.dataDidChange()
            app.showToast("已删除账单")
            dismiss()
        } catch {
            app.showToast("删除失败：\(error.localizedDescription)")
        }
    }
}

import SwiftUI


struct LanguageSettingsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            Section {
                ForEach(AppLanguage.allCases) { language in
                    Button {
                        select(language)
                    } label: {
                        HStack {
                            Text(language.titleKey)
                                .foregroundStyle(.primary)
                            Spacer()
                            if app.language == language {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(app.language == language ? .isSelected : [])
                    .accessibilityIdentifier("language.\(language.rawValue)")
                }
            } header: {
                Text("应用语言")
            } footer: {
                Text("界面语言与地区、基准货币和交易货币彼此独立。切换后整页与后续菜单会立即使用新语言，不会修改任何账单数据。")
            }
        }
        .navigationTitle("语言")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func select(_ language: AppLanguage) {
        do {
            var updated = try app.settings.fetch()
            updated.language = language.rawValue
            _ = try app.settings.update(updated)
            app.dataDidChange()
        } catch {
            app.showToast("保存语言失败：\(error.localizedDescription)")
        }
    }
}

struct AppearanceSettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var showResetConfirmation = false

    var body: some View {
        Form {
            Section {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        select(mode)
                    } label: {
                        HStack {
                            Image(systemName: icon(for: mode))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 24)
                            Text(mode.title)
                                .foregroundStyle(.primary)
                            Spacer()
                            if app.appearance == mode {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(app.appearance == mode ? .isSelected : [])
                    .accessibilityIdentifier("appearance.\(mode.rawValue)")
                }
            } header: {
                Text("外观")
            } footer: {
                Text("「跟随系统」会随 iOS 的浅色 / 深色设置自动切换。选择只保存在本机。")
            }

            Section {
                ForEach(TransactionType.allCases) { type in
                    Button {
                        setDefaultType(type)
                    } label: {
                        HStack {
                            Text(type.title).foregroundStyle(.primary)
                            Spacer()
                            if app.appSettings.defaultType == type {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("defaultType.\(type.rawValue)")
                }
            } header: {
                Text("默认记账类型")
            } footer: {
                Text("打开「记一笔」时默认选择的类型。若该类型有最近使用过的分类，会自动显示并选中它。你随时可以在表单中切换。")
            }

            Section {
                Button("恢复默认设置", role: .destructive) {
                    showResetConfirmation = true
                }
                .accessibilityIdentifier("settings.resetDefaults")
            } header: {
                Text("恢复默认设置")
            } footer: {
                Text("只重置语言、外观、默认记账类型、顶部统计和时间跨度等显示偏好。不会删除账单、分类、标签、商户、常用分类、自定义图标、基准货币、汇率或任何历史数据。")
            }

            Section("显示与可访问性") {
                Label("支持系统动态字体", systemImage: "textformat.size")
                Label("支持旁白（VoiceOver）与语义色", systemImage: "accessibility")
                Label("金额始终带 +/- 符号与收支文字，不只依赖颜色", systemImage: "plusminus")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .navigationTitle("外观与偏好")
        .navigationBarTitleDisplayMode(.inline)
        .alert("恢复默认设置？", isPresented: $showResetConfirmation) {
            Button("恢复默认", role: .destructive) {
                do {
                    try app.resetDisplayPreferences()
                    app.showToast("已恢复默认显示设置，账单和业务数据未变")
                } catch {
                    app.showToast("恢复默认设置失败：\(error.localizedDescription)")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只会重置显示偏好；不会清除账单、分类、标签、商户、自定义图标、基准货币、汇率或历史数据。")
        }
    }

    private func icon(for mode: AppearanceMode) -> String {
        switch mode {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }

    private func select(_ mode: AppearanceMode) {
        var updated = app.appSettings
        updated.appearance = mode.rawValue
        do {
            try app.settings.update(updated)
            app.dataDidChange()
        } catch {
            app.showToast("保存外观失败：\(error.localizedDescription)")
        }
    }

    private func setDefaultType(_ type: TransactionType) {
        var updated = app.appSettings
        updated.defaultType = type
        do {
            try app.settings.update(updated)
            app.dataDidChange()
        } catch {
            app.showToast("保存偏好失败：\(error.localizedDescription)")
        }
    }
}

struct AboutTipView: View {
    @Environment(AppModel.self) private var app
    @State private var store = TippingStore()
    @State private var requestedTips = false

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "版本 \(short)（\(build)）"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 70, height: 70)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Personal Ledger")
                        .font(.title2.bold())
                    Text(version)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

                VStack(alignment: .leading, spacing: 12) {
                    Text("本地数据")
                        .font(.headline)
                    factRow(icon: "iphone", title: "保存在当前设备", text: "账单、分类、标签和设置保存在这台 iPhone。")
                    factRow(icon: "person.crop.circle.badge.xmark", title: "不需要账号", text: "无需注册或登录；当前版本不提供云端同步。")
                    factRow(icon: "nosign", title: "没有广告", text: "没有广告，也没有第三方行为追踪 SDK。")
                    factRow(icon: "externaldrive", title: "备份由你掌握", text: "在「数据管理」可导出 CSV 或完整 JSON 备份，并在本机恢复。")
                    factRow(icon: "lock.open", title: "功能保持开放", text: "不设置会员等级，也不用付费解锁核心功能。")
                    factRow(icon: "heart", title: "打赏完全自愿", text: "打赏不影响任何功能和使用体验。")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                tipSection
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("关于 Personal Ledger")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var tipSection: some View {
        Text("自愿打赏")
            .font(.headline)
        Text("打赏完全自愿，不解锁任何功能。价格以 App Store 在你所在地区显示的本地化价格为准。")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

        if !store.products.isEmpty {
            ForEach(store.products, id: \.id) { product in
                Button {
                    Task { await store.purchase(product) }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(product.displayName)
                                .foregroundStyle(.primary)
                            if !product.description.isEmpty {
                                Text(product.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 8)
                        Text(product.displayPrice)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(product.displayName)，\(product.displayPrice)")
                .accessibilityIdentifier("tip.product.\(product.id)")
            }
        } else if !requestedTips {
            Text("本页不会自动访问 App Store；点击下方按钮后查看当前地区可用的打赏档位。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("查看打赏档位") {
                requestedTips = true
                Task { await store.load() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("tip.load")
        } else if store.isLoading {
            HStack(spacing: 8) {
                ProgressView()
                Text("正在读取 App Store 打赏项目…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else if let error = store.errorMessage {
            InlineNotice(icon: "exclamationmark.triangle.fill", text: error, tint: .orange)
        } else {
            Text("当前 App Store 地区没有返回可用的打赏项目，不影响任何功能。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        if let message = store.message {
            InlineNotice(icon: "checkmark.circle.fill", text: message, tint: .ledgerIncome)
        }
    }

    private func factRow(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.localized(title)).font(.subheadline.weight(.semibold))
                Text(L10n.localized(text))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

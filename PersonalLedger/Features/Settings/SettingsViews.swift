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
                Text("只重置语言、外观、默认记账类型、顶部统计、时间跨度、记一笔币种输入等显示偏好。不会删除账单、分类、标签、商户、常用分类、自定义图标、基准货币、汇率或任何历史数据。")
            }

            Section("显示与可访问性") {
                Label("支持系统动态字体", systemImage: "textformat.size")
                Label("支持旁白（VoiceOver）与语义色", systemImage: "accessibility")
                Label("金额用黑色数字，支出以负号区分，不只依赖颜色", systemImage: "plusminus")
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

struct AboutView: View {
    @Environment(AppModel.self) private var app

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
                    Text("账页")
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
                    factRow(icon: "externaldrive", title: "备份由你掌握", text: "在「数据管理」可导出完整 JSON 备份，并用 JSON 或 .plbackup 在本机恢复。")
                    factRow(icon: "lock.open", title: "核心功能免费", text: "核心记账功能始终免费；可选 Pro 一次买断，解锁便捷功能。")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                proSection
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("关于账页")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var proSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: app.pro.isPro ? "checkmark.seal.fill" : "crown.fill")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("账页 Pro")
                    .font(.headline)
                Spacer(minLength: 8)
                Text(app.pro.isPro ? "已解锁" : "一次买断")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text("账页 Pro：一次买断，解锁自动备份、范围备份合并、自定义分类图标和顶部指标自定义。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                ProUpgradeView()
            } label: {
                HStack {
                    Text("查看账页 Pro")
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
                .frame(minHeight: 36)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about.pro")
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

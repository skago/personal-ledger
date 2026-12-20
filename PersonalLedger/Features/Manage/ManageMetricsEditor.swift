import SwiftUI

/// Pick up to four metrics and order them with explicit accessible arrows.
/// Saving only updates the preference string; it never touches ledger rows.
struct ManageMetricsEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var selection: [ManageMetric] = []
    @State private var didLoad = false
    @State private var errorMessage: String?

    private var available: [ManageMetric] {
        ManageMetric.allCases.filter { !selection.contains($0) }
    }

    var body: some View {
        List {
            Section {
                if selection.isEmpty {
                    Text("尚未选择统计指标。最多可以显示 4 项。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(selection) { metric in
                    HStack(spacing: 10) {
                        Image(systemName: metric.icon)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)
                        Text(metric.title)
                        Spacer(minLength: 4)
                        Button {
                            move(metric, by: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .buttonStyle(.borderless)
                        .disabled(selection.first == metric)
                        .accessibilityLabel("\(metric.title)上移")
                        .accessibilityIdentifier("metricEditor.up.\(metric.rawValue)")
                        Button {
                            move(metric, by: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .buttonStyle(.borderless)
                        .disabled(selection.last == metric)
                        .accessibilityLabel("\(metric.title)下移")
                        .accessibilityIdentifier("metricEditor.down.\(metric.rawValue)")
                        Button(role: .destructive) {
                            selection.removeAll { $0 == metric }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("移除\(metric.title)")
                        .accessibilityIdentifier("metricEditor.remove.\(metric.rawValue)")
                    }
                }
            } header: {
                Text(L10n.localized("已显示（\(selection.count)/\(ManageMetric.maximumSelectionCount)）"))
            } footer: {
                Text("使用上/下箭头调整展示顺序。点按首页的指标即可进入对应的账单列表或管理页面。")
            }

            Section {
                ForEach(available) { metric in
                    Button {
                        add(metric)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: metric.icon)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 24)
                            Text(metric.title)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(selection.count >= ManageMetric.maximumSelectionCount)
                    .accessibilityIdentifier("metricEditor.add.\(metric.rawValue)")
                }
            } header: {
                Text("未展示")
            } footer: {
                if selection.count >= ManageMetric.maximumSelectionCount {
                    Text("最多显示 4 项；先在“已显示”中移除一项，再从“未展示”添加。")
                } else {
                    Text("最多显示 4 项。点按未展示的指标即可添加到顶部概览。")
                }
            }
        }
        .navigationTitle("顶部统计")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
                    .accessibilityIdentifier("metricEditor.cancel")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("metricEditor.save")
            }
        }
        .task(id: app.dataVersion) {
            guard !didLoad else { return }
            selection = ManageMetric.decode(app.appSettings.metricsConfig)
            didLoad = true
        }
        .alert("保存失败", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: {
            Text(L10n.localized(errorMessage ?? ""))
        }
    }

    private func add(_ metric: ManageMetric) {
        guard selection.count < ManageMetric.maximumSelectionCount,
              !selection.contains(metric) else { return }
        selection.append(metric)
    }

    private func move(_ metric: ManageMetric, by offset: Int) {
        guard let index = selection.firstIndex(of: metric) else { return }
        let destination = index + offset
        guard selection.indices.contains(destination) else { return }
        selection.swapAt(index, destination)
    }

    private func save() {
        guard app.canUse(.headlineMetrics) else {
            errorMessage = "此功能当前不可用。"
            return
        }
        do {
            var updated = try app.settings.fetch()
            updated.metricsConfig = ManageMetric.encode(selection)
            _ = try app.settings.update(updated)
            app.dataDidChange()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

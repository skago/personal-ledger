import SwiftUI

struct TagPickerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let selectedIds: Set<String>
    let onDone: (Set<String>) -> Void

    @State private var selected: Set<String>
    @State private var usages: [TagUsage] = []
    @State private var loading = true
    @State private var errorMessage: String?

    init(selectedIds: Set<String>, onDone: @escaping (Set<String>) -> Void) {
        self.selectedIds = selectedIds
        self.onDone = onDone
        _selected = State(initialValue: selectedIds)
    }

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    LoadingStateView(label: "正在读取标签…")
                } else if let errorMessage {
                    ErrorStateView(message: errorMessage) { load() }
                } else if usages.isEmpty {
                    EmptyStateView(icon: "tag", title: "还没有标签",
                                   message: "可在「管理标签」中新建标签，再回来选择。")
                } else {
                    List {
                        Section {
                            ForEach(usages) { usage in
                                Button {
                                    toggle(usage.tag.id)
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(Color(hex: usage.tag.color))
                                            .frame(width: 12, height: 12)
                                        Text(usage.tag.name)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(L10n.localized("\(usage.transactionCount) 笔"))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Image(systemName: selected.contains(usage.tag.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(usage.tag.id) ? Color.accentColor : Color.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selected.contains(usage.tag.id) ? .isSelected : [])
                                .accessibilityIdentifier("tagPicker.row.\(usage.tag.id)")
                            }
                        } footer: {
                            Text("同一笔账单可以选择多个标签，标签不会改变收支类型或分类。")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("选择标签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("管理标签") { TagListView() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        let live = Set(usages.map(\.tag.id))
                        onDone(selected.intersection(live))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("tagPicker.done")
                }
            }
            .task(id: app.dataVersion) { load() }
        }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func load() {
        do {
            usages = try app.tags.fetchAllWithUsage()
            selected = selected.intersection(Set(usages.map(\.tag.id)))
            errorMessage = nil
            loading = false
        } catch {
            if usages.isEmpty { errorMessage = error.localizedDescription }
            loading = false
        }
    }
}

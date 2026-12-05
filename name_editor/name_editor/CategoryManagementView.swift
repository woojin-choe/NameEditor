import SwiftUI

struct CategoryManagementView: View {
    @EnvironmentObject var store: CategoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAddSheet = false
    @State private var editingCategory: Category? = nil

    var body: some View {
        NavigationStack {
            Group {
                if store.categories.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "folder")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(NametagPalette.inkMuted)
                        Button {
                            showAddSheet = true
                        } label: {
                            Text("카테고리 추가")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(NametagPalette.inkPrimary)
                                .padding(.horizontal, 20)
                                .frame(height: 42)
                                .background(Capsule().fill(NametagPalette.accentSoft))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.categories) { cat in
                            CategoryRow(category: cat)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    editingCategory = cat
                                }
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowBackground(NametagPalette.surface)
                        }
                        .onDelete { offsets in
                            store.delete(at: offsets)
                        }
                        .onMove { from, to in
                            store.categories.move(fromOffsets: from, toOffset: to)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(.insetGrouped)
                }
            }
            .background(NametagPalette.canvas.ignoresSafeArea())
            .navigationTitle("카테고리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.categories.isEmpty {
                        EditButton()
                            .foregroundStyle(NametagPalette.inkSecondary)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                            .foregroundStyle(NametagPalette.inkPrimary)
                    }

                    Button("닫기") { dismiss() }
                        .foregroundStyle(NametagPalette.inkSecondary)
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddEditCategoryView(mode: .add)
                .environmentObject(store)
        }
        .sheet(item: $editingCategory) { cat in
            AddEditCategoryView(mode: .edit(cat))
                .environmentObject(store)
        }
    }
}

struct CategoryRow: View {
    let category: Category

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(category.color)
                .frame(width: 12, height: 12)

            VStack(alignment: .leading, spacing: 3) {
                Text(category.name)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(NametagPalette.inkPrimary)
                Text(category.format)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(NametagPalette.inkMuted)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NametagPalette.inkMuted.opacity(0.6))
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    CategoryManagementView()
        .environmentObject(CategoryStore())
}

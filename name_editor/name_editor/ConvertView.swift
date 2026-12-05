import SwiftUI

struct ConvertView: View {
    @EnvironmentObject var store: CategoryStore
    let onQuickAddCategory: () -> Void
    let onOpenContacts: () -> Void

    @State private var nameInputs: [String] = [""]
    @State private var copied: Bool = false
    @FocusState private var focusedIndex: Int?

    private var selectedCategory: Category? {
        store.selectedCategory
    }

    private var slotCount: Int {
        selectedCategory?.nameCount ?? 1
    }

    private var formattedResult: String? {
        guard let cat = selectedCategory else { return nil }
        let trimmed = nameInputs.prefix(cat.nameCount).map { $0.trimmingCharacters(in: .whitespaces) }
        guard !(trimmed.first?.isEmpty ?? true) else { return nil }
        return cat.apply(to: Array(trimmed))
    }

    private var activeColor: Color {
        selectedCategory?.color ?? NametagPalette.accent
    }

    var body: some View {
        VStack(spacing: 22) {
            // 1. Soft Pastel Category Strip (Proximity + Similarity)
            categoryStrip

            // 2. Clean Name Input(s)
            VStack(spacing: 10) {
                ForEach(0..<slotCount, id: \.self) { index in
                    inputField(index: index)
                }
            }

            // 3. Live Result Preview (Figure-Ground)
            resultPreview

            // 4. Single Clear Primary Copy Action + Contacts Batch Action
            VStack(spacing: 10) {
                copyButton
                contactsBatchButton
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(NametagPalette.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(NametagPalette.border, lineWidth: 1)
                )
                .shadow(color: Color(hex: "7C6B4B").opacity(0.08), radius: 26, y: 12)
        )
        .onTapGesture { focusedIndex = nil }
        .onChange(of: store.selectedCategoryID) { _, _ in
            syncSlotCount()
            copied = false
        }
        .onAppear {
            syncSlotCount()
        }
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.categories) { cat in
                    CategoryChip(
                        category: cat,
                        isSelected: selectedCategory?.id == cat.id
                    ) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.select(cat)
                            copied = false
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }

                Button(action: onQuickAddCategory) {
                    Image(systemName: "plus")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(NametagPalette.inkSecondary)
                        .frame(width: 36, height: 36)
                        .background(
                            Circle()
                                .fill(NametagPalette.softField)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("카테고리 추가")
            }
            .padding(.horizontal, 2)
        }
    }

    private func inputField(index: Int) -> some View {
        let binding = nameInputBinding(for: index)
        return HStack(spacing: 10) {
            TextField(
                slotCount > 1 ? "이름 \(index + 1)" : "이름 입력",
                text: binding
            )
            .focused($focusedIndex, equals: index)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(NametagPalette.inkPrimary)
            .submitLabel(index < slotCount - 1 ? .next : .done)
            .onSubmit {
                if index < slotCount - 1 {
                    focusedIndex = index + 1
                } else {
                    focusedIndex = nil
                    if formattedResult != nil { copyResult() }
                }
            }

            if !binding.wrappedValue.isEmpty {
                Button {
                    binding.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(NametagPalette.inkMuted)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("입력 지우기")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(NametagPalette.softField)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            focusedIndex == index ? activeColor.opacity(0.85) : Color.clear,
                            lineWidth: 1.5
                        )
                )
        )
    }

    private var resultPreview: some View {
        VStack(spacing: 4) {
            if let text = formattedResult {
                Text(text)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(NametagPalette.inkPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                Text(selectedCategory?.format ?? "카테고리를 추가해 주세요")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundStyle(NametagPalette.inkMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    copied
                        ? NametagPalette.mintSoft
                        : (formattedResult != nil ? activeColor.opacity(0.20) : NametagPalette.softField.opacity(0.65))
                )
        )
        .animation(.easeInOut(duration: 0.2), value: formattedResult)
        .animation(.easeInOut(duration: 0.2), value: copied)
    }

    private var copyButton: some View {
        let isReady = formattedResult != nil
        return Button(action: copyResult) {
            HStack(spacing: 8) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 16, weight: .semibold))
                Text(copied ? "복사됨" : "복사")
                    .font(.system(size: 16.5, weight: .bold))
            }
            .foregroundStyle(copied ? NametagPalette.mintDeep : (isReady ? NametagPalette.inkPrimary : NametagPalette.inkMuted))
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                Capsule()
                    .fill(
                        copied
                            ? NametagPalette.mint.opacity(0.45)
                            : (isReady ? activeColor.opacity(0.65) : NametagPalette.softField)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!isReady)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: copied)
        .animation(.easeInOut(duration: 0.2), value: isReady)
    }

    private var contactsBatchButton: some View {
        Button(action: onOpenContacts) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                Text("연락처 자동 정리 추천")
                    .font(.system(size: 14.5, weight: .semibold))
            }
            .foregroundStyle(NametagPalette.inkPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                Capsule()
                    .fill(NametagPalette.accentSoft)
                    .overlay(Capsule().stroke(NametagPalette.accent.opacity(0.6), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func syncSlotCount() {
        let count = slotCount
        if nameInputs.count < count {
            nameInputs.append(contentsOf: Array(repeating: "", count: count - nameInputs.count))
        } else if nameInputs.count > count {
            nameInputs = Array(nameInputs.prefix(count))
        }
    }

    private func nameInputBinding(for index: Int) -> Binding<String> {
        Binding(
            get: { nameInputs.count > index ? nameInputs[index] : "" },
            set: {
                while nameInputs.count <= index { nameInputs.append("") }
                nameInputs[index] = $0
                copied = false
            }
        )
    }

    private func copyResult() {
        guard let text = formattedResult else { return }
        UIPasteboard.general.string = text
        store.addHistory(
            result: text,
            originalName: nameInputs
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " / "),
            categoryName: selectedCategory?.name ?? ""
        )
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { copied = false }
        }
    }
}

// MARK: - CategoryChip

struct CategoryChip: View {
    let category: Category
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(category.color)
                    .frame(width: 8, height: 8)
                Text(category.name)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? NametagPalette.inkPrimary : NametagPalette.inkSecondary)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(
                Capsule()
                    .fill(isSelected ? category.softTint : NametagPalette.softField)
                    .overlay(
                        Capsule()
                            .stroke(isSelected ? category.color.opacity(0.85) : Color.clear, lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - HistorySheetView (Secondary Action from Top-Right)

struct HistorySheetView: View {
    @EnvironmentObject var store: CategoryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "clock")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(NametagPalette.inkMuted)
                        Text("최근 기록 없음")
                            .font(.system(size: 14))
                            .foregroundStyle(NametagPalette.inkMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.history) { item in
                            HistoryRow(item: item)
                                .listRowBackground(NametagPalette.surface)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(.insetGrouped)
                }
            }
            .background(NametagPalette.canvas.ignoresSafeArea())
            .navigationTitle("최근 기록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.history.isEmpty {
                        Button("지우기") {
                            store.clearHistory()
                        }
                        .foregroundStyle(NametagPalette.rose)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .foregroundStyle(NametagPalette.inkPrimary)
                }
            }
        }
    }
}

struct HistoryRow: View {
    let item: HistoryItem
    @State private var copied = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.result)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(NametagPalette.inkPrimary)
                Text("\(item.categoryName) · \(item.timeString)")
                    .font(.system(size: 12))
                    .foregroundStyle(NametagPalette.inkMuted)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                UIPasteboard.general.string = item.result
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation { copied = false }
                }
            } label: {
                Text(copied ? "✓" : "복사")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(copied ? NametagPalette.mintDeep : NametagPalette.inkSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(
                        Capsule()
                            .fill(copied ? NametagPalette.mintSoft : NametagPalette.softField)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ConvertView(onQuickAddCategory: {}, onOpenContacts: {})
        .environmentObject(CategoryStore())
        .padding()
        .background(NametagPalette.canvas)
}

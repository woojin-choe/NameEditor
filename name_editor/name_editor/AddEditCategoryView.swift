import SwiftUI

enum CategoryMode {
    case add
    case edit(Category)
}

struct AddEditCategoryView: View {
    @EnvironmentObject var store: CategoryStore
    @Environment(\.dismiss) var dismiss

    let mode: CategoryMode

    @State private var name: String = ""
    @State private var textSegments: [String] = ["", ""]
    @State private var colorHex: String = Category.colorPresets[0]
    @FocusState private var focusedSegment: Int?

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var nameCount: Int { textSegments.count - 1 }

    private var format: String {
        var result = textSegments[0]
        for i in 1..<textSegments.count {
            result += "{이름\(i)}" + textSegments[i]
        }
        return result
    }

    private var previewText: String {
        guard !format.isEmpty else { return "" }
        let samples = ["홍길동", "닉네임", "별명"]
        return (0..<nameCount).reduce(format) { f, i in
            f.replacingOccurrences(of: "{이름\(i + 1)}", with: samples[min(i, samples.count - 1)])
        }
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var selectedColor: Color {
        Color(hex: colorHex)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("기본 정보") {
                    TextField("카테고리 이름 (예: 광운대 동기)", text: $name)
                        .font(.system(size: 15.5))
                        .foregroundStyle(NametagPalette.inkPrimary)

                    VStack(alignment: .leading, spacing: 10) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(0..<textSegments.count, id: \.self) { i in
                                    TextField(
                                        segmentPlaceholder(index: i),
                                        text: segmentBinding(for: i)
                                    )
                                    .focused($focusedSegment, equals: i)
                                    .font(.system(size: 15, design: .monospaced))
                                    .foregroundStyle(NametagPalette.inkPrimary)
                                    .frame(minWidth: 48)
                                    .fixedSize()

                                    if i < textSegments.count - 1 {
                                        nameChip(index: i + 1)
                                    }
                                }

                                if nameCount < 3 {
                                    Button {
                                        withAnimation(.spring(response: 0.28)) {
                                            textSegments.append("")
                                        }
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "plus")
                                                .font(.caption.weight(.bold))
                                            Text("이름")
                                                .font(.caption.weight(.semibold))
                                        }
                                        .foregroundStyle(NametagPalette.inkSecondary)
                                        .padding(.horizontal, 10)
                                        .frame(height: 30)
                                        .background(Capsule().fill(Color.white))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(12)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(NametagPalette.softField)
                        )

                        if nameCount > 1 {
                            HStack {
                                Spacer()
                                Button {
                                    withAnimation(.spring(response: 0.28)) {
                                        textSegments.removeLast()
                                        if focusedSegment == textSegments.count {
                                            focusedSegment = nil
                                        }
                                    }
                                } label: {
                                    Text("이름 슬롯 줄이기")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(NametagPalette.rose)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(NametagPalette.surface)

                if !previewText.isEmpty {
                    Section("미리보기") {
                        Text(previewText)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(NametagPalette.inkPrimary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selectedColor.opacity(0.22))
                            )
                    }
                    .listRowBackground(NametagPalette.surface)
                }

                Section("파스텔 색상") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 9), spacing: 12) {
                        ForEach(Category.colorPresets, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle()
                                        .stroke(NametagPalette.inkPrimary.opacity(0.65), lineWidth: colorHex == hex ? 2.5 : 0)
                                        .padding(2)
                                )
                                .scaleEffect(colorHex == hex ? 1.14 : 1.0)
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.25)) {
                                        colorHex = hex
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(NametagPalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(NametagPalette.canvas.ignoresSafeArea())
            .navigationTitle(isEditing ? "카테고리 수정" : "카테고리 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("취소") { dismiss() }
                        .foregroundStyle(NametagPalette.inkSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEditing ? "저장" : "추가") { save() }
                        .fontWeight(.semibold)
                        .disabled(!isValid)
                        .foregroundStyle(isValid ? NametagPalette.accentDeep : NametagPalette.inkMuted)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("완료") { focusedSegment = nil }
                        .fontWeight(.semibold)
                }
            }
            .onAppear { setupInitialValues() }
        }
    }

    private func nameChip(index: Int) -> some View {
        Text("{이름\(index)}")
            .font(.system(size: 13.5, weight: .bold))
            .foregroundStyle(NametagPalette.inkPrimary)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(selectedColor.opacity(0.45))
            )
            .padding(.horizontal, 2)
    }

    private func segmentPlaceholder(index: Int) -> String {
        if index == 0 { return "앞" }
        if index == textSegments.count - 1 { return "뒤" }
        return "사이"
    }

    private func segmentBinding(for index: Int) -> Binding<String> {
        Binding(
            get: { textSegments.count > index ? textSegments[index] : "" },
            set: { if textSegments.count > index { textSegments[index] = $0 } }
        )
    }

    private func setupInitialValues() {
        guard case .edit(let cat) = mode else { return }
        name = cat.name
        colorHex = cat.colorHex

        var segments: [String] = []
        var remaining = cat.format
        var i = 1

        while true {
            let token = "{이름\(i)}"
            if let range = remaining.range(of: token) {
                segments.append(String(remaining[remaining.startIndex..<range.lowerBound]))
                remaining = String(remaining[range.upperBound...])
                i += 1
            } else { break }
        }

        if segments.isEmpty, let range = remaining.range(of: "{이름}") {
            segments.append(String(remaining[remaining.startIndex..<range.lowerBound]))
            remaining = String(remaining[range.upperBound...])
        }

        segments.append(remaining)
        textSegments = segments.count >= 2 ? segments : ["", ""]
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedFormat = format.trimmingCharacters(in: .whitespaces)

        switch mode {
        case .add:
            store.add(Category(name: trimmedName, format: trimmedFormat, colorHex: colorHex))
        case .edit(let existing):
            var updated = existing
            updated.name = trimmedName
            updated.format = trimmedFormat
            updated.colorHex = colorHex
            store.update(updated)
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismiss()
    }
}

#Preview {
    AddEditCategoryView(mode: .add)
        .environmentObject(CategoryStore())
}

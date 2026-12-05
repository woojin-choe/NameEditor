import Contacts
import SwiftUI

private enum ContactsSheetTab: String {
    case recommend
    case manual
}

private enum AutoFormatStyle: CaseIterable, Hashable {
    case slash
    case underscore
    case space
    case parens

    var label: String {
        switch self {
        case .slash: return "/"
        case .underscore: return "_"
        case .space: return "띄어쓰기"
        case .parens: return "(괄호)"
        }
    }

    func formatString(keyword: String) -> String {
        switch self {
        case .slash: return "\(keyword)/{이름1}"
        case .underscore: return "\(keyword)_{이름1}"
        case .space: return "\(keyword) {이름1}"
        case .parens: return "{이름1}(\(keyword))"
        }
    }

    func apply(keyword: String, name: String) -> String {
        switch self {
        case .slash: return "\(keyword)/\(name)"
        case .underscore: return "\(keyword)_\(name)"
        case .space: return "\(keyword) \(name)"
        case .parens: return "\(name)(\(keyword))"
        }
    }
}

private enum DetailPlacementStyle: CaseIterable, Hashable {
    case slash
    case parens
    case none

    var label: String {
        switch self {
        case .slash: return "뒤에 / 특징"
        case .parens: return "뒤에 (특징)"
        case .none: return "특징 제외"
        }
    }

    func append(detail: String, to base: String) -> String {
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        switch self {
        case .slash: return "\(base)/\(trimmed)"
        case .parens: return "\(base) (\(trimmed))"
        case .none: return base
        }
    }
}

struct ContactBatchRenameSheet: View {
    @EnvironmentObject var store: CategoryStore
    @ObservedObject var contactsManager: ContactsManager
    let category: Category?
    let onCompleted: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tab: ContactsSheetTab = .recommend
    @State private var searchText = ""
    @State private var selectedIDs: Set<String> = []
    @State private var excludedAutoIDs: Set<String> = []
    @State private var groupStyles: [String: AutoFormatStyle] = [:]
    @State private var detailStyles: [String: DetailPlacementStyle] = [:]
    @State private var expandedGroupIDs: Set<String> = []
    @State private var isMergeMode = false
    @State private var mergeSelectedIDs: [String] = []
    @State private var mergeTargetID: String?
    @State private var keepMergedTitleAsDetail = false
    @State private var extraInputs: [String] = []
    @State private var isSaving = false
    @State private var errorText: String?

    private var activeManualCategory: Category? {
        category ?? store.selectedCategory ?? store.categories.first
    }

    private var filteredContacts: [ContactEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return contactsManager.contacts }
        return contactsManager.contacts.filter {
            $0.displayName.lowercased().contains(q) ||
            $0.organization.lowercased().contains(q) ||
            $0.phone.lowercased().contains(q)
        }
    }

    private var selectedEntries: [ContactEntry] {
        contactsManager.contacts.filter { selectedIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if contactsManager.isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(NametagPalette.accentDeep)
                        Text("연락처 패턴을 분석하고 있어요")
                            .font(.system(size: 13.5))
                            .foregroundStyle(NametagPalette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !contactsManager.hasAccess {
                    permissionDeniedView
                } else {
                    tabSelector

                    if tab == .recommend {
                        recommendationsBody
                    } else {
                        manualBody
                    }
                }
            }
            .background(NametagPalette.canvas.ignoresSafeArea())
            .navigationTitle("연락처 정리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if tab == .recommend && contactsManager.hasAccess && contactsManager.recommendations.count >= 2 {
                        Button(isMergeMode ? "취소" : "합치기") {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                isMergeMode.toggle()
                                if !isMergeMode {
                                    mergeSelectedIDs = []
                                    mergeTargetID = nil
                                    keepMergedTitleAsDetail = false
                                }
                            }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isMergeMode ? NametagPalette.rose : NametagPalette.accentDeep)
                    } else if tab == .manual && contactsManager.hasAccess && !filteredContacts.isEmpty {
                        let allVisibleSelected = filteredContacts.allSatisfy { selectedIDs.contains($0.id) }
                        Button(allVisibleSelected ? "전체 해제" : "전체 선택") {
                            if allVisibleSelected {
                                for c in filteredContacts { selectedIDs.remove(c.id) }
                            } else {
                                for c in filteredContacts { selectedIDs.insert(c.id) }
                            }
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(NametagPalette.inkSecondary)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .foregroundStyle(NametagPalette.inkPrimary)
                }
            }
            .alert("오류", isPresented: Binding(
                get: { errorText != nil },
                set: { if !$0 { errorText = nil } }
            )) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
            .task {
                if let cat = activeManualCategory, cat.nameCount > 1 {
                    extraInputs = Array(repeating: "", count: cat.nameCount - 1)
                }
                await contactsManager.requestAccessAndFetch(categories: store.categories)
            }
        }
    }

    // MARK: - Top Tab Pill (자동 추천 | 직접 선택)

    private var tabSelector: some View {
        HStack(spacing: 4) {
            tabButton(
                title: "자동 추천",
                badge: contactsManager.recommendations.reduce(0) { $0 + $1.changes.count },
                value: .recommend
            )
            tabButton(title: "직접 선택", badge: 0, value: .manual)
        }
        .padding(4)
        .background(
            Capsule()
                .fill(NametagPalette.softField)
                .overlay(Capsule().stroke(NametagPalette.border, lineWidth: 1))
        )
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func tabButton(title: String, badge: Int, value: ContactsSheetTab) -> some View {
        let active = tab == value
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                tab = value
                if value != .recommend {
                    isMergeMode = false
                    mergeSelectedIDs = []
                    mergeTargetID = nil
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(active ? NametagPalette.accentSoft : NametagPalette.surface))
                }
            }
            .font(.system(size: 13.5, weight: active ? .bold : .medium))
            .foregroundStyle(active ? NametagPalette.inkPrimary : NametagPalette.inkSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(Capsule().fill(active ? NametagPalette.surface : Color.clear))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 1. Auto Reverse Recommendation Tab

    private var recommendationsBody: some View {
        Group {
            if contactsManager.recommendations.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(NametagPalette.mintDeep)
                    Text("형식이 어긋난 연락처가 없어요")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(NametagPalette.inkPrimary)
                    Text("소속·그룹이나 이름에 공통 태그가 있는\n연락처가 생기면 자동으로 추천해 드려요.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(NametagPalette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                    Button {
                        withAnimation { tab = .manual }
                    } label: {
                        Text("직접 선택해서 바꾸기")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(NametagPalette.inkPrimary)
                            .padding(.horizontal, 18)
                            .frame(height: 40)
                            .background(Capsule().fill(NametagPalette.accentSoft))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: isMergeMode ? 10 : 16) {
                            ForEach(contactsManager.recommendations) { group in
                                if isMergeMode {
                                    mergeSelectableCard(group)
                                } else {
                                    recommendationCard(group)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 28)
                    }

                    if isMergeMode {
                        mergeBottomBar
                    }
                }
            }
        }
    }

    private func mergeSelectableCard(_ group: ContactRecommendationGroup) -> some View {
        let isSelected = mergeSelectedIDs.contains(group.id)
        let isTarget = mergeTargetID == group.id
        let sampleNames = group.changes.prefix(3).map(\.extractedName).joined(separator: ", ")

        return Button {
            toggleMergeSelection(group)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isSelected ? group.color : NametagPalette.softField)
                        .frame(width: 26, height: 26)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(NametagPalette.inkPrimary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(group.title)
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(NametagPalette.inkPrimary)
                        Text(group.suggestedFormat)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(NametagPalette.inkSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(group.softTint))
                        if isTarget && mergeSelectedIDs.count >= 2 {
                            Text("기준")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(NametagPalette.accentDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(NametagPalette.accentSoft))
                        }
                    }

                    if !sampleNames.isEmpty {
                        Text("\(sampleNames)\(group.changes.count > 3 ? " 외 \(group.changes.count - 3)명" : "")")
                            .font(.system(size: 12))
                            .foregroundStyle(NametagPalette.inkMuted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Text("\(group.changes.count)명")
                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                    .foregroundStyle(NametagPalette.inkSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? group.softTint.opacity(0.65) : NametagPalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(isSelected ? group.color : NametagPalette.border, lineWidth: isSelected ? 1.8 : 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var mergeBottomBar: some View {
        let selectedGroups = mergeSelectedIDs.compactMap { id in
            contactsManager.recommendations.first(where: { $0.id == id })
        }
        let canMerge = selectedGroups.count >= 2

        return VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(NametagPalette.border)

            if canMerge {
                VStack(alignment: .leading, spacing: 8) {
                    Text("어떤 그룹으로 합칠까요?")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NametagPalette.inkSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(selectedGroups) { g in
                                let isTarget = mergeTargetID == g.id
                                Button {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        mergeTargetID = g.id
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle().fill(g.color).frame(width: 8, height: 8)
                                        Text(g.title)
                                            .font(.system(size: 13, weight: isTarget ? .bold : .medium))
                                    }
                                    .foregroundStyle(NametagPalette.inkPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 32)
                                    .background(
                                        Capsule()
                                            .fill(isTarget ? g.color.opacity(0.55) : NametagPalette.softField)
                                            .overlay(
                                                Capsule().stroke(isTarget ? g.color : Color.clear, lineWidth: 1.5)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            keepMergedTitleAsDetail.toggle()
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: keepMergedTitleAsDetail ? "checkmark.square.fill" : "square")
                                .font(.system(size: 14))
                                .foregroundStyle(keepMergedTitleAsDetail ? NametagPalette.accentDeep : NametagPalette.inkMuted)
                            Text("합쳐지는 그룹 이름을 뒤 특징에 유지")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(NametagPalette.inkSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .padding(.horizontal, 20)
            }

            Button {
                executeMerge()
            } label: {
                Text(canMerge ? "\(selectedGroups.count)개 그룹 하나로 합치기" : "합칠 그룹을 2개 이상 선택하세요")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(canMerge ? NametagPalette.inkPrimary : NametagPalette.inkMuted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        Capsule()
                            .fill(canMerge ? NametagPalette.accent : NametagPalette.softField)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canMerge)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .background(NametagPalette.canvas)
    }

    private func toggleMergeSelection(_ group: ContactRecommendationGroup) {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
            if let idx = mergeSelectedIDs.firstIndex(of: group.id) {
                mergeSelectedIDs.remove(at: idx)
                if mergeTargetID == group.id {
                    mergeTargetID = mergeSelectedIDs.first
                }
            } else {
                mergeSelectedIDs.append(group.id)
                if mergeTargetID == nil || (group.existingCategory != nil && contactsManager.recommendations.first(where: { $0.id == mergeTargetID })?.existingCategory == nil) {
                    mergeTargetID = group.id
                }
            }
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func executeMerge() {
        guard mergeSelectedIDs.count >= 2,
              let target = mergeTargetID ?? mergeSelectedIDs.first else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            contactsManager.mergeRecommendations(
                groupIDs: mergeSelectedIDs,
                targetID: target,
                keepMergedTitleAsDetail: keepMergedTitleAsDetail
            )
            isMergeMode = false
            mergeSelectedIDs = []
            mergeTargetID = nil
            keepMergedTitleAsDetail = false
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func targetName(
        for item: RecommendedContactChange,
        in group: ContactRecommendationGroup,
        formatStyle: AutoFormatStyle,
        detailStyle: DetailPlacementStyle
    ) -> String {
        let base: String
        if let existing = group.existingCategory {
            base = existing.apply(to: [item.extractedName, item.entry.nickname])
        } else {
            base = formatStyle.apply(keyword: group.keyword, name: item.extractedName)
        }
        return detailStyle.append(detail: item.extractedDetail, to: base)
    }

    private func recommendationCard(_ group: ContactRecommendationGroup) -> some View {
        let style = groupStyles[group.id] ?? .slash
        let detailStyle = detailStyles[group.id] ?? .slash
        let hasDetails = group.changes.contains { !$0.extractedDetail.isEmpty }
        let baseFormat = group.existingCategory?.format ?? style.formatString(keyword: group.keyword)
        let formatLabel: String = {
            guard hasDetails else { return baseFormat }
            switch detailStyle {
            case .slash: return "\(baseFormat)/{특징}"
            case .parens: return "\(baseFormat) ({특징})"
            case .none: return baseFormat
            }
        }()

        let includedChanges = group.changes.filter { !excludedAutoIDs.contains($0.entry.id) }
        let isExpanded = expandedGroupIDs.contains(group.id)
        let previewLimit = 5
        let visibleChanges = (isExpanded || group.changes.count <= previewLimit)
            ? group.changes
            : Array(group.changes.prefix(previewLimit))

        return VStack(alignment: .leading, spacing: 14) {
            // Card Header
            HStack(spacing: 8) {
                Circle()
                    .fill(group.color)
                    .frame(width: 10, height: 10)
                Text(group.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(NametagPalette.inkPrimary)
                Text(formatLabel)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(NametagPalette.inkSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(group.softTint))
                Spacer()
                Text("\(includedChanges.count)명")
                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                    .foregroundStyle(NametagPalette.inkSecondary)
            }

            // Detail placement pills (뒤에 / 특징 | 뒤에 (특징) | 특징 제외)
            if hasDetails {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(DetailPlacementStyle.allCases, id: \.self) { option in
                            let selected = detailStyle == option
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    detailStyles[group.id] = option
                                }
                            } label: {
                                Text(option.label)
                                    .font(.system(size: 12, weight: selected ? .bold : .medium))
                                    .foregroundStyle(selected ? NametagPalette.inkPrimary : NametagPalette.inkSecondary)
                                    .padding(.horizontal, 11)
                                    .frame(height: 30)
                                    .background(
                                        Capsule()
                                            .fill(selected ? group.color.opacity(0.48) : NametagPalette.softField)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Format style chips for newly discovered groups
            if group.existingCategory == nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(AutoFormatStyle.allCases, id: \.self) { option in
                            let selected = style == option
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    groupStyles[group.id] = option
                                }
                            } label: {
                                Text(option.label)
                                    .font(.system(size: 12, weight: selected ? .bold : .medium))
                                    .foregroundStyle(selected ? NametagPalette.inkPrimary : NametagPalette.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(
                                        Capsule()
                                            .fill(selected ? group.color.opacity(0.45) : NametagPalette.softField)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Contact change rows (pre-checked; tap to toggle exception)
            VStack(spacing: 0) {
                ForEach(visibleChanges) { item in
                    let isIncluded = !excludedAutoIDs.contains(item.entry.id)
                    let finalName = targetName(for: item, in: group, formatStyle: style, detailStyle: detailStyle)

                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if isIncluded { excludedAutoIDs.insert(item.entry.id) }
                            else { excludedAutoIDs.remove(item.entry.id) }
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(isIncluded ? group.color : NametagPalette.softField)
                                    .frame(width: 22, height: 22)
                                if isIncluded {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(NametagPalette.inkPrimary)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.entry.displayName)
                                        .font(.system(size: 13))
                                        .foregroundStyle(NametagPalette.inkMuted)
                                        .strikethrough(isIncluded, color: NametagPalette.inkMuted.opacity(0.6))
                                        .lineLimit(1)

                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(NametagPalette.inkMuted)

                                    Text(finalName)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(isIncluded ? NametagPalette.inkPrimary : NametagPalette.inkMuted)
                                        .lineLimit(1)
                                }

                                Text(item.reason)
                                    .font(.system(size: 11))
                                    .foregroundStyle(NametagPalette.inkMuted)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if item.id != visibleChanges.last?.id {
                        Divider().overlay(NametagPalette.border.opacity(0.7))
                    }
                }
            }

            // Expand / collapse button for large groups (e.g. 61 contacts)
            if group.changes.count > previewLimit {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        if isExpanded { expandedGroupIDs.remove(group.id) }
                        else { expandedGroupIDs.insert(group.id) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(isExpanded ? "접기" : "나머지 \(group.changes.count - previewLimit)명 더 보기")
                            .font(.system(size: 12.5, weight: .semibold))
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(NametagPalette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(NametagPalette.softField)
                    )
                }
                .buttonStyle(.plain)
            }

            // One-tap unify button
            Button {
                applyRecommendationGroup(group, style: style, detailStyle: detailStyle)
            } label: {
                HStack(spacing: 6) {
                    if isSaving {
                        ProgressView().tint(NametagPalette.inkPrimary)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    Text("\(includedChanges.count)명 한 번에 통일")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(includedChanges.isEmpty ? NametagPalette.inkMuted : NametagPalette.inkPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    Capsule()
                        .fill(includedChanges.isEmpty ? NametagPalette.softField : group.color.opacity(0.68))
                )
            }
            .buttonStyle(.plain)
            .disabled(includedChanges.isEmpty || isSaving)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(NametagPalette.surface)
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(NametagPalette.border, lineWidth: 1))
                .shadow(color: Color(hex: "7C6B4B").opacity(0.06), radius: 14, y: 6)
        )
    }

    // MARK: - 2. Manual Select Tab

    private var manualBody: some View {
        VStack(spacing: 0) {
            if let cat = activeManualCategory {
                manualHeaderCard(cat)
                searchBar

                if filteredContacts.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(NametagPalette.inkMuted)
                        Text("표시할 연락처가 없어요")
                            .font(.system(size: 14))
                            .foregroundStyle(NametagPalette.inkMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(filteredContacts) { entry in
                            contactRow(entry, category: cat)
                                .listRowBackground(NametagPalette.surface)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(.insetGrouped)
                }

                manualBottomBar(cat)
            } else {
                Text("먼저 카테고리를 추가해 주세요")
                    .font(.system(size: 14))
                    .foregroundStyle(NametagPalette.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func manualHeaderCard(_ cat: Category) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(cat.color).frame(width: 10, height: 10)
                Text(cat.name)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(NametagPalette.inkPrimary)
                Text(cat.format)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(NametagPalette.inkSecondary)
                Spacer()
            }

            if cat.nameCount > 1 {
                ForEach(0..<(cat.nameCount - 1), id: \.self) { idx in
                    TextField(
                        "이름 \(idx + 2) 공통 입력 (비우면 닉네임 사용)",
                        text: Binding(
                            get: { idx < extraInputs.count ? extraInputs[idx] : "" },
                            set: {
                                while extraInputs.count <= idx { extraInputs.append("") }
                                extraInputs[idx] = $0
                            }
                        )
                    )
                    .font(.system(size: 14))
                    .foregroundStyle(NametagPalette.inkPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(RoundedRectangle(cornerRadius: 10).fill(NametagPalette.surface))
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(cat.softTint)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(NametagPalette.inkMuted)
            TextField("이름, 소속 또는 번호 검색", text: $searchText)
                .font(.system(size: 14.5))
                .foregroundStyle(NametagPalette.inkPrimary)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(NametagPalette.inkMuted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(NametagPalette.surface)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(NametagPalette.border, lineWidth: 1))
        )
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func contactRow(_ entry: ContactEntry, category: Category) -> some View {
        let isSelected = selectedIDs.contains(entry.id)
        let preview = contactsManager.formattedName(for: entry, category: category, extraInputs: extraInputs)

        return Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                if isSelected { selectedIDs.remove(entry.id) }
                else { selectedIDs.insert(entry.id) }
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isSelected ? category.color : NametagPalette.softField)
                        .frame(width: 24, height: 24)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(NametagPalette.inkPrimary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(NametagPalette.inkPrimary)

                    if isSelected {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                            Text(preview)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(NametagPalette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(category.softTint))
                    } else {
                        let sub = !entry.organization.isEmpty ? entry.organization : entry.phone
                        if !sub.isEmpty {
                            Text(sub)
                                .font(.system(size: 12))
                                .foregroundStyle(NametagPalette.inkMuted)
                                .monospacedDigit()
                        }
                    }
                }

                Spacer(minLength: 4)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func manualBottomBar(_ cat: Category) -> some View {
        let count = selectedIDs.count
        return VStack(spacing: 0) {
            Divider().overlay(NametagPalette.border)
            Button {
                applyManualRename(category: cat)
            } label: {
                HStack(spacing: 8) {
                    if isSaving { ProgressView().tint(NametagPalette.inkPrimary) }
                    Text(count > 0 ? "\(count)명 연락처 이름 변경" : "변경할 연락처를 선택하세요")
                        .font(.system(size: 16, weight: .bold))
                }
                .foregroundStyle(count > 0 ? NametagPalette.inkPrimary : NametagPalette.inkMuted)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    Capsule()
                        .fill(count > 0 ? cat.color.opacity(0.75) : NametagPalette.softField)
                )
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || isSaving)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(NametagPalette.canvas)
        }
    }

    private var permissionDeniedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(NametagPalette.inkMuted)
            Text("연락처 접근 권한이 필요합니다")
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(NametagPalette.inkPrimary)
            Text("설정의 개인정보 보호 > 연락처에서\nNametag을 허용해 주세요.")
                .font(.system(size: 13.5))
                .foregroundStyle(NametagPalette.inkSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("설정 열기")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(NametagPalette.inkPrimary)
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .background(Capsule().fill(NametagPalette.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Actions

    private func applyRecommendationGroup(
        _ group: ContactRecommendationGroup,
        style: AutoFormatStyle,
        detailStyle: DetailPlacementStyle
    ) {
        let targets = group.changes.filter { !excludedAutoIDs.contains($0.entry.id) }
        guard !targets.isEmpty else { return }

        let pairs: [(entry: ContactEntry, newName: String)] = targets.compactMap { item in
            let finalName = targetName(for: item, in: group, formatStyle: style, detailStyle: detailStyle)
            guard finalName != item.entry.displayName else { return nil }
            return (item.entry, finalName)
        }
        guard !pairs.isEmpty else { return }

        isSaving = true
        Task {
            do {
                let records = try await contactsManager.applyChanges(pairs)
                // 신규 발견 그룹이면 카테고리로도 자동 등록
                if group.existingCategory == nil {
                    let formatStr = style.formatString(keyword: group.keyword)
                    let exists = store.categories.contains {
                        $0.name.caseInsensitiveCompare(group.title) == .orderedSame || $0.format == formatStr
                    }
                    if !exists {
                        store.add(Category(name: group.title, format: formatStr, colorHex: group.colorHex))
                    }
                }
                for rec in records {
                    let original = [rec.originalFamilyName, rec.originalGivenName]
                        .filter { !$0.isEmpty }
                        .joined(separator: "")
                    store.addHistory(
                        result: rec.formattedName,
                        originalName: original,
                        categoryName: group.title
                    )
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                isSaving = false
                onCompleted(records.count)
                dismiss()
            } catch {
                isSaving = false
                errorText = error.localizedDescription
            }
        }
    }

    private func applyManualRename(category: Category) {
        let targets = selectedEntries
        guard !targets.isEmpty else { return }
        isSaving = true
        Task {
            do {
                let records = try await contactsManager.batchRename(
                    entries: targets,
                    category: category,
                    extraInputs: extraInputs
                )
                for rec in records {
                    let original = [rec.originalFamilyName, rec.originalGivenName]
                        .filter { !$0.isEmpty }
                        .joined(separator: "")
                    store.addHistory(
                        result: rec.formattedName,
                        originalName: original,
                        categoryName: category.name
                    )
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                isSaving = false
                onCompleted(records.count)
                dismiss()
            } catch {
                isSaving = false
                errorText = error.localizedDescription
            }
        }
    }
}

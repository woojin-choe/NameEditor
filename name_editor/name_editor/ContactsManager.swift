import Combine
import Contacts
import Foundation
import SwiftUI

struct ContactEntry: Identifiable, Hashable {
    let id: String
    let familyName: String
    let givenName: String
    let nickname: String
    let organization: String
    let department: String
    let jobTitle: String
    let groupNames: [String]
    let phone: String

    var displayName: String {
        let joined = [familyName, givenName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "")
        if !joined.isEmpty { return joined }
        if !nickname.isEmpty { return nickname }
        return phone.isEmpty ? "이름 없음" : phone
    }
}

struct ContactUndoRecord: Identifiable {
    let id: String
    let originalFamilyName: String
    let originalGivenName: String
    let formattedName: String
}

struct RecommendedContactChange: Identifiable, Hashable {
    var id: String { entry.id }
    let entry: ContactEntry
    let extractedName: String
    let extractedDetail: String
    let proposedName: String
    let reason: String
}

struct ContactRecommendationGroup: Identifiable {
    let id: String
    let keyword: String
    let title: String
    let existingCategory: Category?
    let suggestedFormat: String
    let colorHex: String
    let changes: [RecommendedContactChange]

    var color: Color { Color(hex: colorHex) }
    var softTint: Color { color.opacity(0.22) }
}

enum ContactsError: LocalizedError {
    case permissionDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "연락처 접근 권한이 필요합니다. 설정에서 허용해 주세요."
        case .saveFailed(let reason):
            return "연락처를 저장하지 못했습니다: \(reason)"
        }
    }
}

@MainActor
final class ContactsManager: ObservableObject {
    @Published var contacts: [ContactEntry] = []
    @Published var recommendations: [ContactRecommendationGroup] = []
    @Published var authorizationStatus: CNAuthorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
    @Published var isLoading = false
    @Published var lastUndoRecords: [ContactUndoRecord] = []

    private let contactStore = CNContactStore()

    var hasAccess: Bool {
        if authorizationStatus == .authorized { return true }
        if #available(iOS 18.0, *), authorizationStatus == .limited { return true }
        return false
    }

    func requestAccessAndFetch(categories: [Category]) async {
        isLoading = true
        defer { isLoading = false }

        let status = CNContactStore.authorizationStatus(for: .contacts)
        authorizationStatus = status

        if status == .notDetermined {
            let granted = (try? await contactStore.requestAccess(for: .contacts)) ?? false
            authorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
            guard granted else { return }
        } else if !hasAccess {
            return
        }

        let fetched = await Task.detached(priority: .userInitiated) { () -> [ContactEntry] in
            let store = CNContactStore()
            var contactToGroups: [String: [String]] = [:]

            if let groups = try? store.groups(matching: nil) {
                let idKey: [CNKeyDescriptor] = [CNContactIdentifierKey as CNKeyDescriptor]
                for group in groups {
                    let gName = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !gName.isEmpty else { continue }
                    let predicate = CNContact.predicateForContactsInGroup(withIdentifier: group.identifier)
                    if let members = try? store.unifiedContacts(matching: predicate, keysToFetch: idKey) {
                        for m in members {
                            contactToGroups[m.identifier, default: []].append(gName)
                        }
                    }
                }
            }

            let keys: [CNKeyDescriptor] = [
                CNContactIdentifierKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactNicknameKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactDepartmentNameKey as CNKeyDescriptor,
                CNContactJobTitleKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var list: [ContactEntry] = []
            try? store.enumerateContacts(with: request) { contact, _ in
                let phone = contact.phoneNumbers.first?.value.stringValue ?? ""
                let entry = ContactEntry(
                    id: contact.identifier,
                    familyName: contact.familyName,
                    givenName: contact.givenName,
                    nickname: contact.nickname,
                    organization: contact.organizationName.trimmingCharacters(in: .whitespacesAndNewlines),
                    department: contact.departmentName.trimmingCharacters(in: .whitespacesAndNewlines),
                    jobTitle: contact.jobTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                    groupNames: contactToGroups[contact.identifier] ?? [],
                    phone: phone
                )
                list.append(entry)
            }
            return list.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
        }.value

        contacts = fetched
        recommendations = Self.buildRecommendations(contacts: fetched, categories: categories)
    }

    func rebuildRecommendations(categories: [Category]) {
        recommendations = Self.buildRecommendations(contacts: contacts, categories: categories)
    }

    func mergeRecommendations(
        groupIDs: [String],
        targetID: String,
        keepMergedTitleAsDetail: Bool = false
    ) {
        let idSet = Set(groupIDs)
        guard idSet.count >= 2,
              let target = recommendations.first(where: { $0.id == targetID && idSet.contains($0.id) }) else {
            return
        }

        var mergedChanges: [RecommendedContactChange] = target.changes
        var seenContactIDs = Set(target.changes.map(\.entry.id))

        for group in recommendations where idSet.contains(group.id) && group.id != target.id {
            let isCohortGroup = Self.isCohortToken(group.keyword)
            let shouldKeepKeyword = keepMergedTitleAsDetail || isCohortGroup

            for item in group.changes where !seenContactIDs.contains(item.entry.id) {
                seenContactIDs.insert(item.entry.id)

                let nameCohort = Self.extractCohortFromName(item.entry.displayName).cohort
                var extraPieces: [String] = []
                if shouldKeepKeyword {
                    extraPieces.append(group.keyword)
                }
                if !nameCohort.isEmpty {
                    extraPieces.append(nameCohort)
                }
                if !item.extractedDetail.isEmpty {
                    extraPieces.append(item.extractedDetail)
                }
                let mergedDetail = Self.mergeDetails(extraPieces)

                let base: String
                if let cat = target.existingCategory {
                    base = cat.apply(to: [item.extractedName, item.entry.nickname])
                } else {
                    base = "\(target.keyword)/\(item.extractedName)"
                }
                let proposed = mergedDetail.isEmpty ? base : "\(base)/\(mergedDetail)"
                let reason = item.reason.isEmpty ? "병합: \(group.title)" : "\(item.reason) · \(group.title)"

                mergedChanges.append(RecommendedContactChange(
                    entry: item.entry,
                    extractedName: item.extractedName,
                    extractedDetail: mergedDetail,
                    proposedName: proposed,
                    reason: reason
                ))
            }
        }

        let combined = ContactRecommendationGroup(
            id: target.id,
            keyword: target.keyword,
            title: target.title,
            existingCategory: target.existingCategory,
            suggestedFormat: target.suggestedFormat,
            colorHex: target.colorHex,
            changes: mergedChanges.sorted {
                $0.extractedName.localizedStandardCompare($1.extractedName) == .orderedAscending
            }
        )

        var updated: [ContactRecommendationGroup] = []
        for group in recommendations {
            if group.id == target.id {
                updated.append(combined)
            } else if !idSet.contains(group.id) {
                updated.append(group)
            }
        }
        recommendations = updated
    }

    func formattedName(for entry: ContactEntry, category: Category, extraInputs: [String]) -> String {
        var names: [String] = [entry.displayName]
        if category.nameCount > 1 {
            for slot in 1..<category.nameCount {
                let extra = slot - 1 < extraInputs.count ? extraInputs[slot - 1].trimmingCharacters(in: .whitespaces) : ""
                if !extra.isEmpty {
                    names.append(extra)
                } else if slot == 1 && !entry.nickname.isEmpty {
                    names.append(entry.nickname)
                } else {
                    names.append("")
                }
            }
        }
        return category.apply(to: names)
    }

    func applyChanges(_ pairs: [(entry: ContactEntry, newName: String)]) async throws -> [ContactUndoRecord] {
        guard hasAccess else { throw ContactsError.permissionDenied }

        let records = try await Task.detached(priority: .userInitiated) { () throws -> [ContactUndoRecord] in
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactGivenNameKey as CNKeyDescriptor,
            ]
            let saveRequest = CNSaveRequest()
            var undoList: [ContactUndoRecord] = []

            for item in pairs {
                guard let contact = try? store.unifiedContact(withIdentifier: item.entry.id, keysToFetch: keys),
                      let mutable = contact.mutableCopy() as? CNMutableContact else {
                    continue
                }
                undoList.append(ContactUndoRecord(
                    id: item.entry.id,
                    originalFamilyName: contact.familyName,
                    originalGivenName: contact.givenName,
                    formattedName: item.newName
                ))
                mutable.familyName = ""
                mutable.givenName = item.newName
                saveRequest.update(mutable)
            }

            do {
                try store.execute(saveRequest)
                return undoList
            } catch {
                throw ContactsError.saveFailed(error.localizedDescription)
            }
        }.value

        lastUndoRecords = records
        return records
    }

    func batchRename(
        entries: [ContactEntry],
        category: Category,
        extraInputs: [String]
    ) async throws -> [ContactUndoRecord] {
        let pairs = entries.map {
            ($0, formattedName(for: $0, category: category, extraInputs: extraInputs))
        }
        return try await applyChanges(pairs)
    }

    func undoLastBatch() async throws -> Int {
        let records = lastUndoRecords
        guard !records.isEmpty else { return 0 }

        let restoredCount = try await Task.detached(priority: .userInitiated) { () throws -> Int in
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactGivenNameKey as CNKeyDescriptor,
            ]
            let saveRequest = CNSaveRequest()
            var count = 0

            for rec in records {
                guard let contact = try? store.unifiedContact(withIdentifier: rec.id, keysToFetch: keys),
                      let mutable = contact.mutableCopy() as? CNMutableContact else {
                    continue
                }
                mutable.familyName = rec.originalFamilyName
                mutable.givenName = rec.originalGivenName
                saveRequest.update(mutable)
                count += 1
            }

            do {
                try store.execute(saveRequest)
                return count
            } catch {
                throw ContactsError.saveFailed(error.localizedDescription)
            }
        }.value

        lastUndoRecords = []
        return restoredCount
    }

    // MARK: - Smart Reverse Recommendation Engine

    private static func buildRecommendations(
        contacts: [ContactEntry],
        categories: [Category]
    ) -> [ContactRecommendationGroup] {
        var groups: [ContactRecommendationGroup] = []
        var claimedContactIDs: Set<String> = []
        var usedKeywords: Set<String> = []

        // 1) 기존 카테고리와 연관되지만 형식이 제각각인 연락처 탐지
        for cat in categories {
            let keywords = extractCategoryKeywords(cat)
            guard !keywords.isEmpty else { continue }
            var matched: [RecommendedContactChange] = []

            for entry in contacts where !claimedContactIDs.contains(entry.id) {
                guard let hit = matchEntry(entry, keywords: keywords) else { continue }
                let baseName = cat.apply(to: [hit.cleanName, entry.nickname])
                let proposed = hit.detail.isEmpty ? baseName : "\(baseName)/\(hit.detail)"
                // 이미 동일한 형식으로 정리된 연락처는 스킵
                guard proposed != entry.displayName, !hit.cleanName.isEmpty else { continue }
                matched.append(RecommendedContactChange(
                    entry: entry,
                    extractedName: hit.cleanName,
                    extractedDetail: hit.detail,
                    proposedName: proposed,
                    reason: hit.reason
                ))
            }

            if !matched.isEmpty {
                for m in matched { claimedContactIDs.insert(m.entry.id) }
                for kw in keywords { usedKeywords.insert(kw.lowercased()) }
                groups.append(ContactRecommendationGroup(
                    id: "cat-\(cat.id.uuidString)",
                    keyword: keywords[0],
                    title: cat.name,
                    existingCategory: cat,
                    suggestedFormat: cat.format,
                    colorHex: cat.colorHex,
                    changes: matched
                ))
            }
        }

        // 2) 아직 카테고리가 없지만 연락처에 공통 패턴(소속·그룹·이름 태그)이 있는 묶음 역추천
        struct CandidateBucket {
            let keyword: String
            var items: [RecommendedContactChange]
            var totalCount: Int
        }

        var buckets: [String: CandidateBucket] = [:]

        func recordCandidate(keyword rawKey: String, entry: ContactEntry, cleanName: String, detail: String, reason: String) {
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.count >= 2, key.count <= 14 else { return }
            let lower = key.lowercased()
            guard !usedKeywords.contains(lower) else { return }
            guard !cleanName.isEmpty, cleanName.lowercased() != lower else { return }

            let proposed = detail.isEmpty ? "\(key)/\(cleanName)" : "\(key)/\(cleanName)/\(detail)"
            var bucket = buckets[lower] ?? CandidateBucket(keyword: key, items: [], totalCount: 0)
            bucket.totalCount += 1
            if proposed != entry.displayName && !bucket.items.contains(where: { $0.entry.id == entry.id }) {
                bucket.items.append(RecommendedContactChange(
                    entry: entry,
                    extractedName: cleanName,
                    extractedDetail: detail,
                    proposedName: proposed,
                    reason: reason
                ))
            }
            buckets[lower] = bucket
        }

        for entry in contacts where !claimedContactIDs.contains(entry.id) {
            // 2-a) 회사/소속 필드 (첫 핵심 키워드 + 나머지 특징 분리)
            if !entry.organization.isEmpty {
                let (orgRoot, orgTail) = splitOrgRootAndTail(entry.organization)
                let (cleanName, nameTrait) = extractNameAndTrait(from: entry.displayName, stripping: orgRoot)
                let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                recordCandidate(keyword: orgRoot, entry: entry, cleanName: cleanName, detail: detail, reason: "소속: \(entry.organization)")
            }
            // 2-b) 연락처 그룹
            for gName in entry.groupNames {
                let (cleanName, nameTrait) = extractNameAndTrait(from: entry.displayName, stripping: gName)
                let orgTail = stripKeywordFromMeta(gName, in: entry.organization)
                let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                recordCandidate(keyword: gName, entry: entry, cleanName: cleanName, detail: detail, reason: "그룹: \(gName)")
            }
            // 2-c) 이름 안에 구분자로 섞인 공통 태그 (예: "포스텍 홍길동", "홍길동(포스텍)", "포스텍_김철수")
            if let parsed = parseTaggedName(entry.displayName) {
                let (cleanName, nameTrait) = extractCohortFromName(parsed.cleanName)
                let orgTail = stripKeywordFromMeta(parsed.tag, in: entry.organization)
                let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                recordCandidate(keyword: parsed.tag, entry: entry, cleanName: cleanName, detail: detail, reason: "이름 태그 감지")
            }
        }

        let sortedBuckets = buckets.values
            .filter { $0.totalCount >= 2 && !$0.items.isEmpty }
            .sorted { $0.items.count > $1.items.count }

        let presets = Category.colorPresets
        var colorIdx = groups.count

        for bucket in sortedBuckets {
            let fresh = bucket.items.filter { !claimedContactIDs.contains($0.entry.id) }
            guard !fresh.isEmpty else { continue }
            // 이미 1개 이상 같은 태그를 가진 연락처가 있고, 통일할 대상이 1명 이상이면 추천
            if bucket.totalCount >= 2 {
                for item in fresh { claimedContactIDs.insert(item.entry.id) }
                let hex = presets[colorIdx % presets.count]
                colorIdx += 1
                groups.append(ContactRecommendationGroup(
                    id: "auto-\(bucket.keyword.lowercased())",
                    keyword: bucket.keyword,
                    title: bucket.keyword,
                    existingCategory: nil,
                    suggestedFormat: "\(bucket.keyword)/{이름1}",
                    colorHex: hex,
                    changes: fresh
                ))
            }
        }

        return groups
    }

    private static func extractCategoryKeywords(_ category: Category) -> [String] {
        var result: [String] = []
        // 포맷에서 {이름1} 등 플레이스홀더와 구분자를 걷어낸 정적 접두/접미 키워드 추출
        let stripped = category.format
            .replacingOccurrences(of: #"\{이름\d*\}"#, with: " ", options: .regularExpression)
        let separators = CharacterSet(charactersIn: "/_-()[]·|,: ")
        for token in stripped.components(separatedBy: separators) {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !result.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                result.append(trimmed)
            }
        }
        let catName = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if catName.count >= 2, !result.contains(where: { $0.caseInsensitiveCompare(catName) == .orderedSame }) {
            result.append(catName)
        }
        return result
    }

    private static func matchEntry(_ entry: ContactEntry, keywords: [String]) -> (cleanName: String, detail: String, reason: String)? {
        for kw in keywords {
            // 1) 이름 안에 키워드가 다른 구분자/위치로 들어있는 경우 (예: "광운대 홍길동", "홍길동(광운대)")
            if let stripped = stripTag(kw, from: entry.displayName), stripped != entry.displayName {
                let (cleanName, nameTrait) = extractCohortFromName(stripped)
                let orgTail = stripKeywordFromMeta(kw, in: entry.organization)
                let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                return (cleanName, detail, "형식 불일치")
            }
            // 2) 소속/부서/그룹 필드에 키워드 포함 (예: "광운대학교 화공", "광운대24 컴공 학생회")
            if kw.count >= 2 {
                if !entry.organization.isEmpty && entry.organization.localizedCaseInsensitiveContains(kw) {
                    let (cleanName, nameTrait) = extractNameAndTrait(from: entry.displayName, stripping: kw)
                    let orgTail = stripKeywordFromMeta(kw, in: entry.organization)
                    let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                    return (cleanName, detail, "소속: \(entry.organization)")
                }
                if !entry.department.isEmpty && entry.department.localizedCaseInsensitiveContains(kw) {
                    let (cleanName, nameTrait) = extractNameAndTrait(from: entry.displayName, stripping: kw)
                    let deptTail = stripKeywordFromMeta(kw, in: entry.department)
                    let detail = mergeDetails([nameTrait, entry.organization, deptTail, entry.jobTitle])
                    return (cleanName, detail, "부서: \(entry.department)")
                }
                if let matchedGroup = entry.groupNames.first(where: { $0.localizedCaseInsensitiveContains(kw) }) {
                    let (cleanName, nameTrait) = extractNameAndTrait(from: entry.displayName, stripping: kw)
                    let orgTail = stripKeywordFromMeta(kw, in: entry.organization)
                    let detail = mergeDetails([nameTrait, orgTail, entry.department, entry.jobTitle])
                    return (cleanName, detail, "그룹: \(matchedGroup)")
                }
            }
        }
        return nil
    }

    /// 소속 문자열에서 키워드(및 '대학교'/'고등학교'/'중학교' 변형)를 떼어내고 학번·학과·직책 등 특징만 추출
    private static func stripKeywordFromMeta(_ keyword: String, in meta: String) -> String {
        let trimmed = meta.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !keyword.isEmpty else { return trimmed }

        let escaped = NSRegularExpression.escapedPattern(for: keyword)
        // "광운대" -> "광운대학교" / "광운대24" / "광운대 " 모두 깔끔히 제거
        let schoolSuffix: String
        if keyword.hasSuffix("대") {
            schoolSuffix = "(?:학교)?"
        } else if keyword.hasSuffix("고") {
            schoolSuffix = "(?:등학교)?"
        } else if keyword.hasSuffix("중") {
            schoolSuffix = "(?:학교)?"
        } else {
            schoolSuffix = ""
        }

        let pattern = escaped + schoolSuffix
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return trimmed
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let removed = regex.stringByReplacingMatches(in: trimmed, range: range, withTemplate: " ")
        return removed
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " /_-·:|()[]"))
    }

    /// "광운대 컴공 23" / "광운대학교 화공" / "광운대24 컴공" -> (루트: "광운대", 특징: "컴공 23" / "화공" / "24 컴공")
    private static func splitOrgRootAndTail(_ org: String) -> (root: String, tail: String) {
        let trimmed = org.trimmingCharacters(in: .whitespacesAndNewlines)
        // 첫 공백/구분자 앞 토큰 분리
        let parts = trimmed.split(maxSplits: 1, whereSeparator: { " /_-·:|".contains($0) })
        let firstToken = String(parts.first ?? "")
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        // "광운대24" 처럼 뒤에 학번 숫자가 바로 붙은 경우 분리
        if let regex = try? NSRegularExpression(pattern: #"^([가-힣A-Za-z]{2,12})(\d{2}(?:학번|기)?)$"#),
           let m = regex.firstMatch(in: firstToken, range: NSRange(firstToken.startIndex..<firstToken.endIndex, in: firstToken)),
           let r1 = Range(m.range(at: 1), in: firstToken),
           let r2 = Range(m.range(at: 2), in: firstToken) {
            let root = normalizeSchoolRoot(String(firstToken[r1]))
            let cohort = String(firstToken[r2])
            let tail = mergeDetails([cohort, rest])
            return (root, tail)
        }

        let normalized = normalizeSchoolRoot(firstToken)
        return (normalized.isEmpty ? trimmed : normalized, rest)
    }

    private static func normalizeSchoolRoot(_ token: String) -> String {
        if token.hasSuffix("대학교"), token.count > 3 {
            return String(token.dropLast(2)) // "광운대학교" -> "광운대"
        }
        if token.hasSuffix("고등학교"), token.count > 4 {
            return String(token.dropLast(3)) // "경희고등학교" -> "경희고"
        }
        if token.hasSuffix("중학교"), token.count > 3 {
            return String(token.dropLast(2)) // "중앙중학교" -> "중앙중"
        }
        return token
    }

    /// 학번/기수/연도 형태인지 판별 (예: "25", "24", "23학번", "5기", "03년생")
    private static func isCohortToken(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.range(of: #"^\d{2,4}(?:학번|기|년생)?$"#, options: .regularExpression) != nil
    }

    /// 이름 앞/뒤에 붙은 학번(예: "21 김찬진", "김찬진 23", "24학번 홍길동")을 순수 이름과 특징으로 분리
    private static func extractCohortFromName(_ raw: String) -> (cleanName: String, cohort: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // 앞 학번: "21 김찬진", "21학번 김찬진", "21_김찬진"
        if let regex = try? NSRegularExpression(pattern: #"^(\d{2}(?:학번|기)?)\s*[\s/_·\-]?\s*([가-힣A-Za-z]{2,10})$"#),
           let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let rCohort = Range(m.range(at: 1), in: trimmed),
           let rName = Range(m.range(at: 2), in: trimmed) {
            return (String(trimmed[rName]), String(trimmed[rCohort]))
        }

        // 뒤 학번: "김찬진 21", "김찬진(21)", "김찬진 23학번"
        if let regex = try? NSRegularExpression(pattern: #"^([가-힣A-Za-z]{2,10})\s*[\(\[]?\s*(\d{2}(?:학번|기)?)\s*[\)\]]?$"#),
           let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let rName = Range(m.range(at: 1), in: trimmed),
           let rCohort = Range(m.range(at: 2), in: trimmed) {
            return (String(trimmed[rName]), String(trimmed[rCohort]))
        }

        return (trimmed, "")
    }

    private static func extractNameAndTrait(from rawName: String, stripping keyword: String) -> (cleanName: String, trait: String) {
        let base = stripTag(keyword, from: rawName) ?? rawName
        let parsed = extractCohortFromName(base)
        return (parsed.cleanName, parsed.cohort)
    }

    /// 여러 출처의 특징 토큰을 중복 없이 자연스럽게 합침 (예: ["21", "컴공"] -> "21 컴공")
    private static func mergeDetails(_ pieces: [String]) -> String {
        var tokens: [String] = []
        var seen: Set<String> = []
        for piece in pieces {
            for word in piece.split(whereSeparator: { " /_-·|".contains($0) }) {
                let w = String(word).trimmingCharacters(in: CharacterSet(charactersIn: "()[]"))
                let key = w.lowercased()
                guard !w.isEmpty, !seen.contains(key) else { continue }
                seen.insert(key)
                tokens.append(w)
            }
        }
        return tokens.joined(separator: " ")
    }

    /// 이름 문자열에서 구분자로 붙은 태그(접두·접미·괄호)를 안전하게 제거하고 순수 이름 추출
    private static func stripTag(_ tag: String, from rawName: String) -> String? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, !trimmed.isEmpty else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: tag)

        // 1) 괄호/대괄호 형태: "홍길동 (광운대)", "[광운대] 홍길동"
        let bracketPatterns = [
            #"\s*[\(\[\{]\s*"# + escaped + #"\s*[\)\]\}]\s*"#,
            #"^\s*"# + escaped + #"\s*[\s/_·\-:|]+\s*"#,
            #"\s*[\s/_·\-:|]+\s*"# + escaped + #"\s*$"#,
        ]

        for pattern in bracketPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                if regex.firstMatch(in: trimmed, range: range) != nil {
                    let cleaned = regex.stringByReplacingMatches(in: trimmed, range: range, withTemplate: "")
                        .trimmingCharacters(in: CharacterSet(charactersIn: " /_-·:|()[]"))
                    if !cleaned.isEmpty { return cleaned }
                }
            }
        }
        return nil
    }

    /// 이름에서 공통 접두/접미/괄호 태그 추출 (2글자 이상 태그만 인정해 한국 성씨 오탐 방지)
    private static func parseTaggedName(_ rawName: String) -> (tag: String, cleanName: String)? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)

        // 괄호 태그: "홍길동(경희고)" or "[경희고] 홍길동"
        if let regex = try? NSRegularExpression(pattern: #"^(.+?)\s*[\(\[]([^\)\]]{2,14})[\)\]]$"#),
           let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let r1 = Range(m.range(at: 1), in: trimmed),
           let r2 = Range(m.range(at: 2), in: trimmed) {
            let name = String(trimmed[r1]).trimmingCharacters(in: .whitespaces)
            let tag = String(trimmed[r2]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, tag.count >= 2 { return (tag, name) }
        }

        if let regex = try? NSRegularExpression(pattern: #"^[\(\[]([^\)\]]{2,14})[\)\]]\s*(.+)$"#),
           let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let r1 = Range(m.range(at: 1), in: trimmed),
           let r2 = Range(m.range(at: 2), in: trimmed) {
            let tag = String(trimmed[r1]).trimmingCharacters(in: .whitespaces)
            let name = String(trimmed[r2]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, tag.count >= 2 { return (tag, name) }
        }

        // 구분자 접두 태그: "광운대 홍길동", "광운대_홍길동", "광운대-홍길동", "광운대/홍길동"
        if let regex = try? NSRegularExpression(pattern: #"^([^\s/_·\-:|]{2,14})\s*[\s/_·\-:|]+\s*([^\s/_·\-:|]{1,12})$"#),
           let m = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let r1 = Range(m.range(at: 1), in: trimmed),
           let r2 = Range(m.range(at: 2), in: trimmed) {
            let tag = String(trimmed[r1]).trimmingCharacters(in: .whitespaces)
            let name = String(trimmed[r2]).trimmingCharacters(in: .whitespaces)
            if tag.count >= 2, name.count >= 1 { return (tag, name) }
        }

        return nil
    }
}

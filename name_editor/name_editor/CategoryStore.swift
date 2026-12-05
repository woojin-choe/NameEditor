import Foundation
import SwiftUI
import Combine

class CategoryStore: ObservableObject {

    @Published var categories: [Category] = [] {
        didSet { persist(categories, key: categoriesKey) }
    }

    @Published var history: [HistoryItem] = [] {
        didSet { persist(history, key: historyKey) }
    }

    @Published var selectedCategoryID: UUID? {
        didSet {
            if let id = selectedCategoryID {
                UserDefaults.standard.set(id.uuidString, forKey: selectedKey)
            } else {
                UserDefaults.standard.removeObject(forKey: selectedKey)
            }
        }
    }

    private let categoriesKey = "ktCategories"
    private let historyKey    = "ktHistory"
    private let selectedKey   = "ktSelectedCategoryID"
    private let maxHistory    = 30

    var selectedCategory: Category? {
        if let id = selectedCategoryID, let match = categories.first(where: { $0.id == id }) {
            return match
        }
        return categories.first
    }

    init() {
        if let saved = load([Category].self, from: categoriesKey) {
            categories = saved
        } else {
            categories = Category.defaults
        }
        history = load([HistoryItem].self, from: historyKey) ?? []

        if let rawID = UserDefaults.standard.string(forKey: selectedKey),
           let uuid = UUID(uuidString: rawID),
           categories.contains(where: { $0.id == uuid }) {
            selectedCategoryID = uuid
        } else {
            selectedCategoryID = categories.first?.id
        }
    }

    // MARK: - Category CRUD

    func add(_ category: Category) {
        categories.append(category)
        selectedCategoryID = category.id
    }

    func update(_ category: Category) {
        guard let idx = categories.firstIndex(where: { $0.id == category.id }) else { return }
        categories[idx] = category
    }

    func delete(at offsets: IndexSet) {
        categories.remove(atOffsets: offsets)
        syncSelection()
    }

    func delete(_ category: Category) {
        categories.removeAll { $0.id == category.id }
        syncSelection()
    }

    func select(_ category: Category?) {
        selectedCategoryID = category?.id
    }

    private func syncSelection() {
        if let id = selectedCategoryID, categories.contains(where: { $0.id == id }) {
            return
        }
        selectedCategoryID = categories.first?.id
    }

    // MARK: - History

    func addHistory(result: String, originalName: String, categoryName: String) {
        let item = HistoryItem(
            result:       result,
            originalName: originalName,
            categoryName: categoryName
        )
        history.insert(item, at: 0)
        if history.count > maxHistory {
            history = Array(history.prefix(maxHistory))
        }
    }

    func clearHistory() {
        history.removeAll()
    }

    func resetAll() {
        categories = Category.defaults
        history = []
        selectedCategoryID = categories.first?.id
    }

    // MARK: - Persistence

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load<T: Decodable>(_ type: T.Type, from key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

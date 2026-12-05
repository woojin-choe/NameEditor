import Foundation
import SwiftUI

// MARK: - Soft Pastel Palette (Gestalt + Apple HIG)

enum NametagPalette {
    static let canvas       = Color(hex: "FDFBF4") // warm creamy pastel ivory
    static let surface      = Color.white
    static let softField    = Color(hex: "F6F3E9")
    static let border       = Color(hex: "EFEBD9")

    static let inkPrimary   = Color(hex: "2B2822") // crisp warm charcoal
    static let inkSecondary = Color(hex: "766F62")
    static let inkMuted     = Color(hex: "A8A193")

    static let accent       = Color(hex: "F7DF84") // soft pastel butter yellow
    static let accentSoft   = Color(hex: "FEF8DC")
    static let accentDeep   = Color(hex: "7D6212") // warm honey-ochre for crisp text

    static let mint         = Color(hex: "8BD8B7")
    static let mintSoft     = Color(hex: "EAF8F1")
    static let mintDeep     = Color(hex: "256C50")

    static let rose         = Color(hex: "F293AA")
    static let roseSoft     = Color(hex: "FFF0F4")
}

// MARK: - Category

struct Category: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var format: String       // 예: "광운대/{이름1}" or "ADA/{이름1}/{이름2}"
    var colorHex: String

    /// 포맷에 포함된 이름 슬롯 개수
    var nameCount: Int {
        var count = 0
        var i = 1
        while format.contains("{이름\(i)}") {
            count = i
            i += 1
        }
        if count == 0 && format.contains("{이름}") { return 1 }
        return max(count, 1)
    }

    /// 이름 배열을 포맷에 대입
    func apply(to names: [String]) -> String {
        var result = format
        result = result.replacingOccurrences(of: "{이름}", with: names.first ?? "")
        for (i, n) in names.enumerated() {
            result = result.replacingOccurrences(of: "{이름\(i + 1)}", with: n)
        }
        return result
    }

    var color: Color { Color(hex: colorHex) }
    var softTint: Color { color.opacity(0.22) }

    /// 부드러운 파스텔 컬러 프리셋 9종 (파스텔 옐로우 대표)
    static let colorPresets: [String] = [
        "F7DF84", // Soft Butter Yellow
        "FFBFA3", // Soft Peach
        "93DCBE", // Soft Mint
        "98BAFF", // Soft Sky
        "FFB3C6", // Soft Rose
        "C3B1FF", // Soft Lavender
        "95DBE0", // Soft Aqua
        "DEB4F5", // Soft Lilac
        "D3CEC2"  // Soft Warm Pebble
    ]

    static let defaults: [Category] = [
        Category(name: "광운대 동기",   format: "광운대/{이름1}",  colorHex: "F7DF84"),
        Category(name: "고등학교 친구", format: "고/{이름1}",      colorHex: "FFBFA3"),
        Category(name: "중학교 친구",   format: "중/{이름1}",      colorHex: "93DCBE"),
        Category(name: "동아리",        format: "동아리/{이름1}",  colorHex: "98BAFF"),
    ]
}

// MARK: - HistoryItem

struct HistoryItem: Identifiable, Codable {
    var id: UUID = UUID()
    var result: String
    var originalName: String
    var categoryName: String
    var date: Date = Date()

    var timeString: String {
        let f = DateFormatter()
        f.dateFormat = "a h:mm"
        f.locale = Locale(identifier: "ko_KR")
        return f.string(from: date)
    }
}

// MARK: - Color + Hex

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:  (a, r, g, b) = (255, (value >> 8) * 17, (value >> 4 & 0xF) * 17, (value & 0xF) * 17)
        case 6:  (a, r, g, b) = (255, value >> 16, value >> 8 & 0xFF, value & 0xFF)
        case 8:  (a, r, g, b) = (value >> 24, value >> 16 & 0xFF, value >> 8 & 0xFF, value & 0xFF)
        default: (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red:     Double(r) / 255,
            green:   Double(g) / 255,
            blue:    Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

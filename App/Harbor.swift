import Foundation

enum Place: String, CaseIterable, Identifiable {
    case photo, price, chat, sky, course
    var id: String { rawValue }
    var title: String {
        switch self {
        case .course: return "七日摄影"
        case .photo: return "拾色相馆"
        case .price: return "接单报价"
        case .chat: return "小曜"
        case .sky: return "观星台"
        }
    }
    var symbol: String {
        switch self {
        case .course: return "photo.on.rectangle.angled"
        case .photo: return "camera.fill"
        case .price: return "yensign.circle.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .sky: return "moon.stars.fill"
        }
    }
}

struct Offer: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "人像拍摄"
    var hours = "3"
    var rate = "120"
    var expenses = "90"
    var margin = "25"
    var deliverable = "交付 9 张精修照片，含一次调整"
    var date = Date()
    struct Total {
        let cost: Decimal
        let price: Decimal
        var balance: Decimal { price-cost }
    }
    static func number(_ text: String) -> Decimal? {
        let raw = text.replacingOccurrences(of:",",with:".")
        let parts = raw.split(separator:".",omittingEmptySubsequences:false)
        guard !raw.isEmpty, raw.count <= 10, parts.count <= 2, !parts[0].isEmpty,
              parts.count == 1 || parts[1].count <= 2,
              raw.allSatisfy({ "0123456789.".contains($0) }) else { return nil }
        return Decimal(string:raw,locale:Locale(identifier:"en_US_POSIX"))
    }
    var total: Total? {
        guard let h = Self.number(hours), let r = Self.number(rate),
              let e = Self.number(expenses), let m = Self.number(margin),
              h > 0, h <= 10000, m <= 95, r <= 1000000, e <= 10000000 else { return nil }
        var subtotal = h*r+e
        guard subtotal > 0 else { return nil }
        var cost = Decimal(), price = Decimal()
        NSDecimalRound(&cost,&subtotal,2,.up)
        var gross = cost*100/(100-m)
        NSDecimalRound(&price,&gross,0,.up)
        return Total(cost:cost,price:price)
    }
    var valid: Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count <= 50 && deliverable.count <= 400 && total != nil
    }
    var external: String {
        guard let total else { return "" }
        return "\(name)\n\(deliverable)\n报价合计 ¥\(total.price) 元"
    }
}

struct Harbor: Codable, Equatable {
    var season = 0
    var garden = 2
    var accent = -1
    var swatches: [Int] = []
    var quotes: [Offer] = []
    var personal = false
    var memory = ""
    var visits: [String:Int] = [:]
    var valid: Bool {
        (0...3).contains(season) && (0...2).contains(garden) &&
        swatches.count <= 24 && (-1...0xffffff).contains(accent) && swatches.allSatisfy { (0...0xffffff).contains($0) } &&
        memory.count <= 500 && visits.allSatisfy { Place(rawValue:$0.key) != nil && (0...1000000).contains($0.value) } &&
        Set(quotes.map(\.id)).count == quotes.count && quotes.allSatisfy(\.valid)
    }
    mutating func collect(_ rgb: Int) {
        guard (0...0xffffff).contains(rgb) else { return }
        accent = rgb
        swatches = [rgb] + swatches.filter { $0 != rgb }.prefix(23)
    }
    mutating func visit(_ place: Place) {
        guard personal, place != .chat else { return }
        visits[place.rawValue] = min(1000000,(visits[place.rawValue] ?? 0)+1)
    }
    var favorite: Place? {
        guard personal else { return nil }
        return Place.allCases.filter { (visits[$0.rawValue] ?? 0) > 0 }
            .max { visits[$0.rawValue,default:0] < visits[$1.rawValue,default:0] }
    }
}

extension Shelf {
    var harbor: Harbor { islandState ?? Harbor() }
    var growth: Int {
        agenda.sessions.count + agenda.plans.reduce(0) { $0 + $1.completed.count } + items.count + harbor.quotes.count + harbor.swatches.count
    }
}
@MainActor extension Vault {
    @discardableResult func decorate(_ edit: (inout Harbor) -> Void) -> Bool {
        var state = shelf.harbor
        edit(&state)
        guard state.valid else { return false }
        guard state != shelf.harbor else { return true }
        var next = shelf
        next.islandState = state
        return commit(next)
    }
}

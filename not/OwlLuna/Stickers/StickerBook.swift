import Foundation

/// What a placed sticker came from, for the row of the ones used last: one of the user's own, or one the app draws.
enum StickerRef: Hashable, Sendable {
    case own(String)
    case art(String)

    init?(_ text: String) {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let name = String(text[text.index(after: colon)...])
        guard !name.isEmpty else { return nil }
        switch text[..<colon] {
        case "own": self = .own(name)
        case "art": self = .art(name)
        default: return nil
        }
    }

    var text: String {
        switch self {
        case .own(let id): "own:\(id)"
        case .art(let name): "art:\(name)"
        }
    }
}

/// What the user calls their own stickers, how they are sorted, and which were used last. Kept beside the pictures
/// themselves as `Stickers/etiketler.json`: a picture with no entry here is a sticker without a name or a category.
struct StickerBook: Equatable, Sendable {
    struct Category: Codable, Hashable, Identifiable, Sendable {
        var id = UUID()
        var name: String
        /// An SF Symbol.
        var symbol: String
    }

    struct Entry: Codable, Hashable, Sendable {
        var name = ""
        var category: UUID?
        var madeAt: Date?
        /// How wide it was on the page it was taken from, in page points, so it is placed at the size it was written.
        var width: Double?
        /// How it was made to look, by `StickerMaking.Look`'s name.
        var look = ""
        /// Light, with nothing behind it, so it needs a dark tile to be seen.
        var isLight = false
        /// What its handwriting was read as, for searching.
        var words = ""

        init() {}

        /// A field an older build didn't write, or wrote as something else, is left at its default.
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            name = (try? values.decodeIfPresent(String.self, forKey: .name)) ?? ""
            category = (try? values.decodeIfPresent(UUID.self, forKey: .category)) ?? nil
            madeAt = (try? values.decodeIfPresent(Date.self, forKey: .madeAt)) ?? nil
            width = (try? values.decodeIfPresent(Double.self, forKey: .width)) ?? nil
            look = (try? values.decodeIfPresent(String.self, forKey: .look)) ?? ""
            isLight = (try? values.decodeIfPresent(Bool.self, forKey: .isLight)) ?? false
            words = (try? values.decodeIfPresent(String.self, forKey: .words)) ?? ""
        }
    }

    static let recentLimit = 18
    static let nameLimit = 60
    static let categoryLimit = 24

    var categories: [Category] = []
    /// By the sticker's id.
    var entries: [String: Entry] = [:]
    /// Newest first.
    var recent: [StickerRef] = []
    /// Where the last sticker was filed, offered again for the next.
    var lastCategory: UUID?

    /// The categories a new library starts with: the lessons. All of them can be renamed or deleted.
    static func starting(named names: [(name: String, symbol: String)]) -> StickerBook {
        StickerBook(categories: names.map { Category(name: $0.name, symbol: $0.symbol) })
    }

    // MARK: Names

    /// A name as it is kept: on one line, with no space round it, and nil when there is nothing left.
    static func tidied(_ name: String, limit: Int) -> String? {
        let line = name.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : String(line.prefix(limit)).trimmingCharacters(in: .whitespaces)
    }

    /// Two names are the same when only their case or accents differ, the way a Turkish reader takes them.
    static func key(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: turkish).lowercased(with: turkish)
            .replacingOccurrences(of: "ı", with: "i")
    }

    private static let turkish = Locale(identifier: "tr_TR")

    // MARK: Categories

    func category(_ id: UUID?) -> Category? {
        id.flatMap { id in categories.first { $0.id == id } }
    }

    func category(named name: String) -> Category? {
        let key = Self.key(name)
        return categories.first { Self.key($0.name) == key }
    }

    /// The category a sticker is in. One whose category is gone is in none.
    func category(of sticker: String) -> UUID? {
        category(entries[sticker]?.category)?.id
    }

    /// The category of that name, made at the end if there is none yet. Nil for a name with nothing in it.
    @discardableResult
    mutating func addCategory(_ name: String, symbol: String) -> UUID? {
        guard let name = Self.tidied(name, limit: Self.categoryLimit) else { return nil }
        if let known = category(named: name) { return known.id }
        let category = Category(name: name, symbol: symbol)
        categories.append(category)
        return category.id
    }

    /// False when the name is empty or another category has it.
    @discardableResult
    mutating func renameCategory(_ id: UUID, to name: String) -> Bool {
        guard let name = Self.tidied(name, limit: Self.categoryLimit), let index = categories.firstIndex(where: { $0.id == id }),
              category(named: name).map({ $0.id == id }) ?? true else { return false }
        categories[index].name = name
        return true
    }

    /// Its stickers stay, in no category.
    mutating func removeCategory(_ id: UUID) {
        categories.removeAll { $0.id == id }
        for (sticker, entry) in entries where entry.category == id { entries[sticker]?.category = nil }
        if lastCategory == id { lastCategory = nil }
    }

    mutating func moveCategory(_ id: UUID, by steps: Int) {
        guard let from = categories.firstIndex(where: { $0.id == id }) else { return }
        let to = min(max(from + steps, 0), categories.count - 1)
        guard to != from else { return }
        categories.insert(categories.remove(at: from), at: to)
    }

    // MARK: Stickers

    mutating func edit(_ sticker: String, _ change: (inout Entry) -> Void) {
        var entry = entries[sticker] ?? Entry()
        change(&entry)
        entries[sticker] = entry
    }

    mutating func forget(_ sticker: String) {
        entries[sticker] = nil
        recent.removeAll { $0 == .own(sticker) }
    }

    mutating func noteUse(_ sticker: StickerRef) {
        recent.removeAll { $0 == sticker }
        recent.insert(sticker, at: 0)
        if recent.count > Self.recentLimit { recent.removeLast(recent.count - Self.recentLimit) }
    }

    /// Whether the sticker's name, its category's name or its handwriting holds every word of what is looked for.
    func matches(_ sticker: String, _ query: String) -> Bool {
        let wanted = Self.key(query).split(whereSeparator: \.isWhitespace)
        guard !wanted.isEmpty else { return true }
        let entry = entries[sticker]
        let held = Self.key([entry?.name ?? "", category(entry?.category)?.name ?? "", entry?.words ?? ""].joined(separator: " "))
        return wanted.allSatisfy { held.contains($0) }
    }

    // MARK: Backups

    /// Takes in what a backup's book knows of the stickers in `arrived`. What this book has of its own stays as it is;
    /// a category of the same name is the same category, whichever library made it.
    mutating func merge(_ other: StickerBook, for arrived: Set<String>) {
        var here: [UUID: UUID] = [:]
        for category in other.categories where arrived.contains(where: { other.entries[$0]?.category == category.id }) {
            if let known = self.category(category.id) ?? self.category(named: category.name) {
                here[category.id] = known.id
            } else {
                categories.append(category)
                here[category.id] = category.id
            }
        }
        for sticker in arrived where entries[sticker] == nil {
            guard var entry = other.entries[sticker] else { continue }
            entry.category = entry.category.flatMap { here[$0] }
            entries[sticker] = entry
        }
    }
}

extension StickerBook: Codable {
    private enum CodingKeys: String, CodingKey { case version, categories, stickers, recent, lastCategory }

    /// One damaged category or entry is left out, and the rest are still read.
    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        categories = try values.decodeIfPresent([Lenient<Category>].self, forKey: .categories)?.compactMap(\.value) ?? []
        entries = try values.decodeIfPresent([String: Lenient<Entry>].self, forKey: .stickers)?.compactMapValues(\.value) ?? [:]
        recent = (try? values.decodeIfPresent([String].self, forKey: .recent))?.compactMap(StickerRef.init) ?? []
        lastCategory = (try? values.decodeIfPresent(UUID.self, forKey: .lastCategory)) ?? nil
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(1, forKey: .version)
        try values.encode(categories, forKey: .categories)
        try values.encode(entries, forKey: .stickers)
        try values.encode(recent.map(\.text), forKey: .recent)
        try values.encodeIfPresent(lastCategory, forKey: .lastCategory)
    }

    static let fileName = "etiketler.json"

    /// Dates are written to a thousandth of a second, so that stickers made one right after the other keep their order.
    /// A book written before that has whole seconds.
    private static let moment = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// Nil for data that isn't a book.
    init?(_ data: Data) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let place = try decoder.singleValueContainer(), text = try place.decode(String.self)
            if let date = (try? Self.moment.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) { return date }
            throw DecodingError.dataCorruptedError(in: place, debugDescription: "Not a date: \(text)")
        }
        guard let book = try? decoder.decode(StickerBook.self, from: data) else { return nil }
        self = book
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var place = encoder.singleValueContainer()
            try place.encode(date.formatted(Self.moment))
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}

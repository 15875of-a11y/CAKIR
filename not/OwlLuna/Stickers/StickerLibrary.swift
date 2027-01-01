import UIKit
import os

/// The user's own stickers with their names and categories, for every window. What is on disk is the truth: a sticker is
/// a picture in `Stickers/`, and the book beside them says what it is called and where it is filed.
@MainActor
@Observable
final class StickerLibrary {
    /// What a list of stickers shows.
    enum Shelf: Hashable, Sendable {
        case all
        /// In no category.
        case loose
        case category(UUID)
    }

    let root: StorageRoot
    /// Newest first.
    private(set) var stickers: [CustomSticker] = []
    private(set) var book = StickerBook()
    private(set) var isLoaded = false

    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private static let log = Logger(category: "stickers")

    init(root: StorageRoot) {
        self.root = root
    }

    /// The lessons of the exam, as the first categories.
    static var lessons: [(name: String, symbol: String)] {
        [(String(localized: "Maths"), "function"), (String(localized: "Geometry"), "triangle"), (String(localized: "Physics"), "atom"),
         (String(localized: "Chemistry"), "flask"), (String(localized: "Biology"), "leaf"), (String(localized: "Turkish"), "textformat.abc")]
    }

    /// Reads the shelf again: a sticker can arrive from a backup, or go, while the app runs.
    func load() async {
        await writing?.value
        let root = root
        let read = await Task.detached(priority: .userInitiated) { (stickers: StickerShelf.list(root), book: StickerShelf.readBook(root)) }.value
        book = read.book ?? .starting(named: Self.lessons)
        stickers = ordered(read.stickers)
        isLoaded = true
    }

    private func ordered(_ found: [CustomSticker]) -> [CustomSticker] {
        // The shelf gives them by the age of their files, which a restored backup changes. The book keeps when they were made.
        let place = Dictionary(uniqueKeysWithValues: found.enumerated().map { ($0.element.id, $0.offset) })
        return found.sorted { a, b in
            if let one = book.entries[a.id]?.madeAt, let other = book.entries[b.id]?.madeAt, one != other { return one > other }
            return (place[a.id] ?? 0) < (place[b.id] ?? 0)
        }
    }

    // MARK: Looking

    func list(_ shelf: Shelf, matching query: String = "") -> [CustomSticker] {
        stickers.filter { sticker in
            let filed = book.category(of: sticker.id)
            let isHere = switch shelf {
            case .all: true
            case .loose: filed == nil
            case .category(let id): filed == id
            }
            return isHere && book.matches(sticker.id, query)
        }
    }

    func count(in category: UUID) -> Int { stickers.count { book.category(of: $0.id) == category } }

    /// What the sticker is called: its own name, or the category it is in, or that it is one of the user's.
    func title(of sticker: CustomSticker) -> String {
        if let name = book.entries[sticker.id]?.name, !name.isEmpty { return name }
        return book.category(book.category(of: sticker.id))?.name ?? String(localized: "My sticker")
    }

    func sticker(_ id: String) -> CustomSticker? { stickers.first { $0.id == id } }

    /// How wide it is placed, in page points: as wide as it was written. Nil leaves it to the page.
    func width(of sticker: CustomSticker) -> CGFloat? { book.entries[sticker.id]?.width.map { CGFloat($0) } }

    /// Ink with nothing behind it, which has to be drawn again for dark paper.
    func isClearInk(_ sticker: CustomSticker) -> Bool { book.entries[sticker.id]?.look == StickerMaking.Look.clear.rawValue }

    func isLight(_ sticker: CustomSticker) -> Bool { book.entries[sticker.id]?.isLight ?? false }

    // MARK: Changing

    /// The category to offer for the next sticker.
    func offer(_ category: UUID) { book.lastCategory = category }

    /// Puts a new sticker on the shelf and files it.
    @discardableResult
    func add(_ made: StickerMaking.Made, name: String, category: UUID?) async throws -> CustomSticker {
        if !isLoaded { await load() }
        let root = root
        let sticker = try await Task.detached(priority: .userInitiated) { try StickerShelf.add(made.png, ink: made.ink, to: root) }.value
        stickers.insert(sticker, at: 0)
        book.edit(sticker.id) {
            $0.name = StickerBook.tidied(name, limit: StickerBook.nameLimit) ?? ""
            $0.category = category
            $0.madeAt = .now
            $0.width = made.width.map(Double.init)
            $0.look = made.look.rawValue
            $0.isLight = made.isLight
        }
        book.lastCategory = category
        save()
        readWords(of: sticker)
        return sticker
    }

    func rename(_ sticker: CustomSticker, to name: String) {
        book.edit(sticker.id) { $0.name = StickerBook.tidied(name, limit: StickerBook.nameLimit) ?? "" }
        save()
    }

    func move(_ sticker: CustomSticker, to category: UUID?) {
        book.edit(sticker.id) { $0.category = category }
        save()
    }

    /// Takes it off the shelf. Pages that carry it keep their own copy.
    func remove(_ sticker: CustomSticker) {
        StickerShelf.remove(sticker)
        StickerThumbs.forget(sticker)
        stickers.removeAll { $0.id == sticker.id }
        book.forget(sticker.id)
        save()
    }

    func noteUse(_ sticker: StickerRef) {
        book.noteUse(sticker)
        save()
    }

    @discardableResult
    func addCategory(_ name: String, symbol: String = "tag") -> UUID? {
        let id = book.addCategory(name, symbol: symbol)
        if id != nil { save() }
        return id
    }

    /// False when the name is empty or taken.
    @discardableResult
    func renameCategory(_ id: UUID, to name: String) -> Bool {
        guard book.renameCategory(id, to: name) else { return false }
        save()
        return true
    }

    func removeCategory(_ id: UUID) {
        book.removeCategory(id)
        save()
    }

    func moveCategory(_ id: UUID, by steps: Int) {
        book.moveCategory(id, by: steps)
        save()
    }

    /// Each write waits for the one before it, so the file ends as the book does.
    private func save() {
        let book = book, root = root, previous = writing
        writing = Task.detached(priority: .utility) {
            await previous?.value
            do { try StickerShelf.writeBook(book, to: root) } catch { Self.log.error("could not save the sticker book: \(error.localizedDescription)") }
        }
    }

    /// Waits for the last change to reach the disk.
    func settle() async { await writing?.value }

    /// Reads the handwriting on a new sticker in its own time, so a search finds it by what is written on it.
    private func readWords(of sticker: CustomSticker) {
        let url = sticker.url, onDark = isLight(sticker)
        Task { [weak self] in
            guard let image = await Task.detached(priority: .utility, operation: { StickerMaking.flat(url, onDark: onDark) }).value,
                  let lines = await NotebookFind.readInBackground(image) else { return }
            let words = lines.map(\.text.string).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let self, !words.isEmpty, stickers.contains(where: { $0.id == sticker.id }) else { return }
            book.edit(sticker.id) { $0.words = String(words.prefix(400)) }
            save()
        }
    }
}

extension CustomSticker {
    /// Its own ink, for a sticker made from handwriting. The file may not be there.
    var inkURL: URL { url.deletingPathExtension().appendingPathExtension("ink") }
    var hasInk: Bool { FileManager.default.fileExists(atPath: inkURL.path(percentEncoded: false)) }
}

extension StickerShelf {
    /// The picture, and the ink it was drawn from when there is some.
    @discardableResult
    static func add(_ png: Data, ink: Data?, to root: StorageRoot) throws -> CustomSticker {
        let sticker = try add(png, to: root)
        if let ink {
            do {
                try ink.write(to: sticker.inkURL, options: .atomic)
            } catch {
                remove(sticker)
                throw error
            }
        }
        return sticker
    }

    private static func bookFile(_ root: StorageRoot) -> URL { root.stickers.appending(path: StickerBook.fileName) }

    /// Nil when there is none yet. A damaged one is set aside, never written over.
    static func readBook(_ root: StorageRoot) -> StickerBook? {
        Quarantine.read(bookFile(root)) { StickerBook($0) }
    }

    static func writeBook(_ book: StickerBook, to root: StorageRoot) throws {
        try FileManager.default.createDirectory(at: root.stickers, withIntermediateDirectories: true)
        try book.encoded().write(to: bookFile(root), options: .atomic)
    }

    /// Brings a backup's stickers in with their ink, their names and their categories, and says how many came. One that is here already stays as it is.
    static func restore(from backup: StorageRoot, to root: StorageRoot) throws -> Int {
        let fileManager = FileManager.default
        let files = (try? fileManager.contentsOfDirectory(at: backup.stickers, includingPropertiesForKeys: nil)) ?? []
        let arriving = files.filter { file in
            file.lastPathComponent != StickerBook.fileName
                && !fileManager.fileExists(atPath: root.stickers.appending(path: file.lastPathComponent).path(percentEncoded: false))
        }
        guard !arriving.isEmpty else { return 0 }
        try fileManager.createDirectory(at: root.stickers, withIntermediateDirectories: true)
        for file in arriving { try fileManager.moveItem(at: file, to: root.stickers.appending(path: file.lastPathComponent)) }
        let pictures = arriving.filter { $0.pathExtension == "png" }.map { $0.deletingPathExtension().lastPathComponent }
        if let old = readBook(backup) {
            var book = readBook(root) ?? StickerBook()
            book.merge(old, for: Set(pictures))
            try writeBook(book, to: root)
        }
        return pictures.count
    }
}

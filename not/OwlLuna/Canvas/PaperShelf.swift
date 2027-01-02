import UIKit
import PencilKit
import PDFKit
import ImageIO

/// Paper the user added from a PDF or a picture. Kept beside the library, as their stickers are, so every notebook can use it.
struct CustomPaper: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    /// A PDF's own size; a picture has none, so it is given the width of US Letter.
    let size: CGSize
    /// What ink is shown for on it, where that is known without looking. See `PaperShelf.tone(of:)`.
    var color: PaperColor = .white

    var isPDF: Bool { url.pathExtension == "pdf" }

    func background(file: String) -> PageBackground { isPDF ? .pdf(file: file, index: 0) : .image(file: file) }

    func fitted(width: CGFloat) -> CGSize {
        CGSize(width: width, height: (width * size.height / max(size.width, 1)).rounded())
    }

    /// A PDF keeps the size it was made at, and a picture takes `width`.
    func newPageSize(width: CGFloat) -> CGSize { isPDF ? size : fitted(width: width) }

    /// The page it makes, drawn from the shelf, for its miniature.
    var preview: NotebookPage { NotebookPaper(id: id, background: background(file: url.lastPathComponent), size: size, color: color).page() }
}

/// The user's paper as one notebook keeps it: its own copy among the notebook's files, and the page that copy makes.
struct NotebookPaper: Sendable, Hashable {
    var id: String
    var background: PageBackground
    var size: CGSize
    /// Midnight for a dark sheet, which is written on in light ink, and white for any other.
    var color: PaperColor = .white

    func page(size: CGSize? = nil) -> NotebookPage {
        var page = NotebookPage(background: background, paperColor: color, size: size ?? self.size)
        page.paperID = id
        return page
    }
}

/// The finished sheets the app comes with: dark pages for questions and for a topic.
enum ReadyPaper {
    private struct Sheet {
        let id: String, file: String, name: String
    }

    /// Kept in notebooks, so an ID never changes.
    private static let sheets: [Sheet] = [
        Sheet(id: "cakir.soru-6", file: "cakir-soru-6", name: String(localized: "Questions · 6 Boxes")),
        Sheet(id: "cakir.soru-4", file: "cakir-soru-4", name: String(localized: "Questions · 4 Boxes")),
        Sheet(id: "cakir.konu-anlatim", file: "cakir-konu-anlatim", name: String(localized: "Topic Notes"))
    ]

    static let all: [CustomPaper] = sheets.compactMap { (sheet: Sheet) -> CustomPaper? in
        guard let url = Bundle.main.url(forResource: sheet.file, withExtension: "pdf") else { return nil }
        return CustomPaper(id: sheet.id, name: sheet.name, url: url, size: PageSize.a4.points, color: .midnight)
    }

    static func has(_ id: String?) -> Bool { id.map { id in all.contains { $0.id == id } } ?? false }
}

enum PaperShelf {
    static let extensions: Set<String> = ["pdf", "jpg", "png"]
    private static let nameLimit = 80

    /// By name.
    static func list(_ root: StorageRoot) -> [CustomPaper] {
        let files = (try? FileManager.default.contentsOfDirectory(at: root.papers, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap(paper(at:)).sorted { a, b in
            let order = a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.id < b.id : order == .orderedAscending
        }
    }

    /// One of the user's own or a ready one.
    static func paper(_ id: String, in root: StorageRoot) -> CustomPaper? {
        ReadyPaper.all.first { $0.id == id } ?? list(root).first { $0.id == id }
    }

    /// What ink is shown for on a paper: one that is dark nearly everywhere, as a black planner is, is written on in light ink.
    static func tone(of paper: CustomPaper) async -> PaperColor {
        guard paper.color == .white else { return paper.color }
        return await Task.detached(priority: .userInitiated) { isDark(paper) ? PaperColor.midnight : .white }.value
    }

    private static func isDark(_ paper: CustomPaper) -> Bool {
        let picture = PageRenderer.image(of: paper.preview, ink: PKDrawing(), assets: paper.url.deletingLastPathComponent(), width: 96)
        guard let image = picture.cgImage else { return false }
        return isDark(size: CGSize(width: 24, height: 24)) { ctx, size in ctx.draw(image, in: CGRect(origin: .zero, size: size)) }
    }

    /// The same for a page of a PDF that is brought in.
    static func isDark(_ page: CGPDFPage) -> Bool {
        let size = PageRenderer.displaySize(of: page)
        guard size.width >= 1, size.height >= 1 else { return false }
        let height: CGFloat = min(max((96 * size.height / size.width).rounded(), 24), 384)
        return isDark(size: CGSize(width: 96, height: height)) { ctx, size in PageRenderer.drawPDFPage(page, in: ctx, size: size) }
    }

    /// Whether four fifths of what is drawn, or more, is dark.
    private static func isDark(size: CGSize, draw: (CGContext, CGSize) -> Void) -> Bool {
        let width = Int(size.width), height = Int(size.height)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.interpolationQuality = .high
        draw(ctx, size)
        guard let data = ctx.data else { return false }
        let dark = UnsafeRawBufferPointer(start: data, count: width * height).reduce(0) { (sum: Int, cell: UInt8) -> Int in cell < 90 ? sum + 1 : sum }
        return dark * 5 >= width * height * 4
    }

    /// Files are named "<name> <id>.<ext>", so the folder alone says what each paper is called and sync copies one file.
    static func paper(at url: URL) -> CustomPaper? {
        let base = url.deletingPathExtension().lastPathComponent
        guard extensions.contains(url.pathExtension), base.count > 37, UUID(uuidString: String(base.suffix(36))) != nil,
              let size = size(of: url) else { return nil }
        return CustomPaper(id: String(base.suffix(36)), name: String(base.dropLast(37)), url: url, size: size)
    }

    /// Keeps the first page of a PDF, upright and with what was written on it, as a PDF of its own. The copy has no lock:
    /// a locked PDF is opened with `password`.
    @discardableResult
    static func add(pdf source: URL, name: String, to root: StorageRoot, password: String = "") throws -> CustomPaper {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        guard let document = CGPDFDocument(source as CFURL) else { throw ImportError.unreadable }
        if document.isEncrypted && !document.isUnlocked && !document.unlockWithPassword(password) { throw ImportError.locked }
        guard let page = document.page(at: 1) else { throw ImportError.empty }
        let bounds = CGRect(origin: .zero, size: PageRenderer.displaySize(of: page))
        guard bounds.width >= 1, bounds.height >= 1 else { throw ImportError.empty }
        let marked = PDFMarks.has(page) ? PDFDocument(url: source) : nil
        if let marked, marked.isLocked { _ = marked.unlock(withPassword: password) }
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            PageRenderer.drawPDFPage(page, in: context.cgContext, size: bounds.size, marks: marked?.page(at: 0).map { .page($0) })
        }
        return try write(data, name: name, ext: "pdf", to: root)
    }

    /// The same for a file chosen in Files. A locked PDF is asked for its password until it opens.
    @discardableResult
    static func add(file source: URL, to root: StorageRoot, password: PDFImport.Password?) async throws -> CustomPaper {
        guard source.pathExtension.lowercased() == "pdf" else {
            return try await Task.detached(priority: .userInitiated) { try add(file: source, to: root) }.value
        }
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        let typed = try await PDFImport.password(for: source, asking: password) { typed in
            guard let document = CGPDFDocument(source as CFURL) else { throw ImportError.unreadable }
            return document.unlockWithPassword(typed)
        }
        let name = source.deletingPathExtension().lastPathComponent
        return try await Task.detached(priority: .userInitiated) { try add(pdf: source, name: name, to: root, password: typed ?? "") }.value
    }

    /// Keeps a picture upright, at most 2,400 px on its long side.
    @discardableResult
    static func add(image data: Data, name: String, to root: StorageRoot) throws -> CustomPaper {
        guard let image = UIImage(data: data) else { throw ImportError.unreadable }
        let picture = try PhotoImport.picture(image, longSide: 2400)
        return try write(picture.data, name: name, ext: picture.ext, to: root)
    }

    @discardableResult
    static func add(file source: URL, to root: StorageRoot) throws -> CustomPaper {
        let name = source.deletingPathExtension().lastPathComponent
        if source.pathExtension.lowercased() == "pdf" { return try add(pdf: source, name: name, to: root) }
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: source) else { throw ImportError.unreadable }
        return try add(image: data, name: name, to: root)
    }

    static func rename(_ paper: CustomPaper, to name: String) throws -> CustomPaper {
        let target = paper.url.deletingLastPathComponent().appending(path: fileName(name: name, id: paper.id, ext: paper.url.pathExtension))
        guard target.lastPathComponent != paper.url.lastPathComponent else { return paper }
        try FileManager.default.moveItem(at: paper.url, to: target)
        return self.paper(at: target) ?? paper
    }

    /// Pages that already use the paper keep their own copy.
    static func remove(_ paper: CustomPaper) {
        try? FileManager.default.removeItem(at: paper.url)
    }

    static func fileName(name: String, id: String, ext: String) -> String { "\(cleaned(name)) \(id).\(ext)" }

    /// A name that can be part of a file's: no slashes, colons or line breaks, no leading dot, and not too long.
    static func cleaned(_ name: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.newlines).union(.controlCharacters)
        var cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: unsafe).joined(separator: "-")
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = String(cleaned.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? String(localized: "Paper") : cleaned
    }

    private static func write(_ data: Data, name: String, ext: String, to root: StorageRoot) throws -> CustomPaper {
        try FileManager.default.createDirectory(at: root.papers, withIntermediateDirectories: true)
        let url = root.papers.appending(path: fileName(name: name, id: UUID().uuidString, ext: ext))
        try data.write(to: url, options: .atomic)
        guard let paper = paper(at: url) else {
            try? FileManager.default.removeItem(at: url)
            throw ImportError.unreadable
        }
        return paper
    }

    private static func size(of url: URL) -> CGSize? {
        if url.pathExtension == "pdf" {
            guard let page = CGPDFDocument(url as CFURL)?.page(at: 1) else { return nil }
            let size = PageRenderer.displaySize(of: page)
            return size.width >= 1 && size.height >= 1 ? size : nil
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, width >= 1, height >= 1 else { return nil }
        let letter = PageSize.letter.points.width
        return CGSize(width: letter, height: (letter * height / width).rounded())
    }
}

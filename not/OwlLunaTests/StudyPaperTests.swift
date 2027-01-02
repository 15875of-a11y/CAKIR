import XCTest
import PencilKit
@testable import OwlLuna

/// The sheets for studying: their words have room in both languages, on every size of paper.
@MainActor
final class StudyPaperTests: XCTestCase {
    private let sheets: [PaperTemplate] = [.topicSheet, .questionSheet, .mistakeLog, .examSheet, .coachingLog]

    private func say(_ code: String) throws -> (StudyPaper.Word) -> String {
        let bundle = try XCTUnwrap(Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)), code)
        return { String(localized: String.LocalizationValue($0.rawValue), bundle: bundle, locale: Locale(identifier: code)) }
    }

    private func area(_ text: String, at point: CGPoint, size: CGFloat, align: StudyPaper.Align, isBold: Bool, spread: CGFloat) -> CGRect {
        let font = isBold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
        let width = (text as NSString).size(withAttributes: [.font: font, .kern: spread]).width - spread
        let x: CGFloat = switch align {
        case .left: point.x
        case .middle: point.x - width / 2
        case .right: point.x - width
        }
        return CGRect(x: x, y: point.y - size * 0.74, width: width, height: size * 0.96)
    }

    func testTheWordsHaveRoomAndStayOnThePage() throws {
        for code in ["en", "tr"] {
            let say = try self.say(code)
            for template in sheets {
                for size in PageSize.allCases {
                    let points = size.points, height = points.height / points.width * 800
                    let page = CGRect(x: 0, y: 0, width: 800, height: height).insetBy(dx: 20, dy: 10)
                    var words: [(text: String, area: CGRect)] = [], rules: [CGRect] = []
                    for mark in StudyPaper.marks(template, height: height, say: say) {
                        switch mark {
                        case .words(let text, let point, let size, let align, _, let isBold, let spread):
                            words.append((text, area(text, at: point, size: size, align: align, isBold: isBold, spread: spread)))
                        case .rule(let start, let end, _):
                            XCTAssertTrue(page.contains(start) && page.contains(end), "\(template) on \(size)")
                            rules.append(CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y))
                        case .box(let rect, _, _), .fill(let rect, _, _, _), .dots(let rect, _):
                            XCTAssertTrue(page.contains(rect), "\(template) on \(size): \(rect)")
                            XCTAssertGreaterThan(min(rect.width, rect.height), 8, "\(template) on \(size)")
                            rules += [CGRect(x: rect.minX, y: rect.minY, width: 0, height: rect.height), CGRect(x: rect.maxX, y: rect.minY, width: 0, height: rect.height)]
                        }
                    }
                    for (index, word) in words.enumerated() {
                        let name = "\(code) \(template) on \(size): \(word.text)"
                        XCTAssertFalse(word.text.isEmpty, name)
                        XCTAssertTrue(page.contains(word.area), name)
                        for other in words[(index + 1)...] { XCTAssertFalse(word.area.insetBy(dx: -2, dy: 0).intersects(other.area), "\(name) and \(other.text)") }
                        for rule in rules { XCTAssertFalse(word.area.intersects(rule), "\(name) is crossed by a line at \(rule)") }
                    }
                }
            }
        }
    }

    func testASheetStaysAsItIsInANotebook() {
        XCTAssertEqual(sheets.map(\.rawValue), ["topicSheet", "questionSheet", "mistakeLog", "examSheet", "coachingLog"], "notebooks keep these names")
        XCTAssertEqual(PaperFamily.allCases.first, .studying)
        XCTAssertEqual(PaperFamily.studying.templates, sheets)
    }

    /// The sheets to be looked at. Only where `TUR_CIKTI` names a folder for them.
    func testContactSheet() throws {
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { throw XCTSkip("no folder for the pictures") }
        for (name, size, columns) in [("pafta-kagit", PageSize.a4, 5), ("pafta-kagit-yatay", PageSize.widescreen, 2)] {
            let pages = [PaperColor.white, .charcoal].flatMap { color in sheets.map { NotebookPage.template($0, color: color, size: size) } }
            let width: CGFloat = columns == 5 ? 420 : 620, tall = width * size.points.height / size.points.width, gap: CGFloat = 14
            let rows = pages.count / columns
            let whole = CGSize(width: (width + gap) * CGFloat(columns) + gap, height: (tall + gap) * CGFloat(rows) + gap)
            let image = UIGraphicsImageRenderer(size: whole, format: UIGraphicsImageRendererFormat(scale: 1.5, opaque: true)).image { context in
                UIColor(white: 0.6, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: whole))
                for (index, page) in pages.enumerated() {
                    let spot = CGPoint(x: gap + CGFloat(index % columns) * (width + gap), y: gap + CGFloat(index / columns) * (tall + gap))
                    PageRenderer.image(of: page, ink: PKDrawing(), assets: FileManager.default.temporaryDirectory, width: width * 1.5)
                        .draw(in: CGRect(x: spot.x, y: spot.y, width: width, height: tall))
                }
            }
            try XCTUnwrap(image.jpegData(compressionQuality: 0.85)).write(to: URL(filePath: folder).appending(path: "\(name).jpg"))
        }
    }
}

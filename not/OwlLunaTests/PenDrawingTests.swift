import XCTest
import SwiftUI
import PencilKit
@testable import OwlLuna

extension XCTestCase {
    /// Keeps what a window shows in the folder `TUR_CIKTI` names, when there is one.
    @MainActor
    func keepPicture(of window: UIWindow, named name: String) {
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { return }
        try? image.jpegData(compressionQuality: 0.9)?.write(to: URL(filePath: folder).appending(path: "\(name).jpg"))
    }
}

/// The pens as they are drawn in the tray and in their options, and the leads a pencil can have.
@MainActor
final class PenDrawingTests: XCTestCase {
    private let black: UInt32 = 0x0000_00FF

    private func image(_ kind: PKInkingTool.InkType, ink: Color = .blue, mark: PenMark? = nil) throws -> CGImage {
        let drawing = PenDrawing(kind: kind, ink: ink, edge: .black, scale: TrayPen.scale, mark: mark)
        let renderer = ImageRenderer(content: Canvas { context, size in drawing.draw(in: &context, size: size) }.frame(width: 60, height: 70))
        renderer.scale = 2
        return try XCTUnwrap(renderer.cgImage)
    }

    private func alphas(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }

    func testEveryKindIsDrawnInItsSlotUnlikeTheOthers() throws {
        var shapes: Set<[UInt8]> = []
        for kind in ToolPreset.kinds {
            let name = ToolPreset.name(of: kind), image = try image(kind), alphas = try alphas(image), width = image.width
            XCTAssertTrue(shapes.insert(alphas).inserted, "\(name) has a shape of its own")
            // Drawn in 60 points, it keeps inside the 38 that a slot of the tray has.
            let spare = (60 - Int(ToolTray.slot)) / 2 * 2
            for row in 0..<image.height {
                for column in 0..<width where column < spare || column >= width - spare {
                    XCTAssertEqual(alphas[row * width + column], 0, "\(name) is no broader than its slot")
                }
            }
            XCTAssertTrue((0..<width).contains { alphas[8 * width + $0] > 60 }, "\(name) has its tip at the top")
            XCTAssertGreaterThan(alphas[(image.height - 1) * width + width / 2], 200, "and its barrel runs off the foot")
        }
    }

    func testAPensMarkSaysItsGradeOrHowBroadItIs() {
        for grade in PencilGrade.allCases {
            var pen = ToolPreset(ink: .pencil, color: black, width: 3)
            grade.set(&pen)
            XCTAssertEqual(PenMark(pen), .grade(grade.rawValue))
        }
        let pen = ToolPreset(ink: .pen, color: black, width: 2.7)
        XCTAssertEqual(PenMark(pen), .dot(pen.widthTravel))
        XCTAssertTrue(PenDrawing.isBright(.yellow))
        XCTAssertFalse(PenDrawing.isBright(.black))
    }

    func testThePencilTheTrayStartsWithIsA2B() throws {
        let pencil = try XCTUnwrap(ToolShelf.starters.first)
        XCTAssertEqual(PencilGrade(pencil), .b2)
        XCTAssertEqual(PencilGrade.b2.width, Double(PKInkingTool.InkType.pencil.defaultWidth), accuracy: 0.001, "as broad as the system's own pencil")
        XCTAssertEqual(PencilGrade.b2.opacity, 1)
    }

    func testLeadsGoFromHardToSoft() {
        let grades = PencilGrade.allCases, range = ToolPreset.widths(of: .pencil)
        for (harder, softer) in zip(grades, grades.dropFirst()) {
            XCTAssertLessThan(harder.width + harder.opacity, softer.width + softer.opacity, "\(softer.rawValue) writes broader or darker than \(harder.rawValue)")
            XCTAssertLessThanOrEqual(harder.opacity, softer.opacity)
            XCTAssertLessThanOrEqual(harder.width, softer.width)
        }
        for grade in grades {
            XCTAssertTrue(range.contains(grade.width), "\(grade.rawValue) is a width a pencil can have")
            var pen = ToolPreset(ink: .pencil, color: 0xD134_38FF, width: 1)
            grade.set(&pen)
            XCTAssertEqual(PencilGrade(pen), grade, "a pencil set like one is told as one")
            XCTAssertEqual(pen.tint, 0xD134_38FF, "and keeps its colour")
            pen.width += 0.4
            XCTAssertNil(PencilGrade(pen), "set otherwise it has none")
        }
        XCTAssertNil(PencilGrade(ToolPreset(ink: .pen, color: black, width: PencilGrade.b2.width)), "only pencils have a grade")
    }

    func testTheSlipShowsALineOfEveryKindAndAPatchOfEveryLead() throws {
        for kind in ToolPreset.kinds {
            let tool = try XCTUnwrap(ToolPreset(ink: kind, color: black, width: Double(kind.defaultWidth)).tool)
            let line = try XCTUnwrap(TrialLine.image(of: tool, dark: false).cgImage)
            XCTAssertGreaterThan(try alphas(line).count { $0 > 40 }, 800, "\(ToolPreset.name(of: kind)) writes on its slip")
        }
        var inks: [Int] = []
        for grade in PencilGrade.allCases {
            let patch = try XCTUnwrap(GradePatch.image(of: grade, color: black, dark: false).cgImage)
            inks.append(try alphas(patch).reduce(0) { $0 + Int($1) })
        }
        XCTAssertEqual(inks, inks.sorted(), "a softer lead shades darker")
        XCTAssertGreaterThan(inks[0], 0)
    }

    func testToolsStandAsDeepAsTheTray() {
        XCTAssertEqual(TrayPenStyle.length(out: 0), ToolTray.height - 1, "a tool runs down to the tray's border")
        XCTAssertEqual(TrayPenStyle.length(out: 12), ToolTray.height + 11, "and the one in hand out over its edge")
    }

    func testTheCaseHoldsSixPensARowAndNoTwoAlike() throws {
        var all: [ToolPreset] = []
        for row in ReadyPens.allCases {
            XCTAssertEqual(row.pens.count, 6, "\(row.rawValue) fills its row")
            for pen in row.pens {
                let name = "\(row.rawValue): \(pen.name())"
                XCTAssertFalse(all.contains { $0.isSameTool(as: pen) }, "\(name) lies there once")
                XCTAssertTrue(ToolPreset.widths(of: try XCTUnwrap(pen.inkType)).contains(pen.width), "\(name) is as broad as its kind can be")
                XCTAssertGreaterThan(try alphas(try XCTUnwrap(CaseSample.image(of: pen, dark: false).cgImage)).count { $0 > 25 }, 150, "\(name) writes on its pocket")
                all.append(pen)
            }
        }
        XCTAssertEqual(ReadyPens.pencils.pens.compactMap(PencilGrade.init), PencilGrade.allCases)
    }

    func testAReadyPenGoesOnTheShelfOnce() throws {
        let toolbox = Toolbox(defaults: nil), ready = ReadyPens.pencils.pens[4]
        let id = try XCTUnwrap(toolbox.addPen(like: ready))
        XCTAssertEqual(toolbox.choice, .pen(id), "it is taken up")
        XCTAssertEqual(toolbox.shelf.usable.count, 5)
        XCTAssertNotEqual(id, ready.id, "and is a pen of its own")
        toolbox.take(.eraser)
        XCTAssertEqual(toolbox.addPen(like: ready), id, "asked for again, it is only taken up")
        XCTAssertEqual(toolbox.choice, .pen(id))
        XCTAssertEqual(toolbox.shelf.usable.count, 5)
        for pen in ReadyPens.highlighters.pens where !toolbox.shelf.isFull { toolbox.addPen(like: pen) }
        XCTAssertTrue(toolbox.shelf.isFull)
        let full = toolbox.choice
        XCTAssertNil(toolbox.addPen(like: ReadyPens.paints.pens[0]), "a full shelf takes no more")
        XCTAssertEqual(toolbox.choice, full)
    }

    /// The pencil pressed harder from row to row: the line of its slip, and the patch of each lead.
    func testASheetOfPencilLinesToLookAt() throws {
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { throw XCTSkip("no folder for the pictures") }
        let presses: [CGFloat] = [0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.85, 1], row: CGFloat = 70, size = CGSize(width: 900, height: row * CGFloat(presses.count))
        let usual = try XCTUnwrap(ToolPreset(ink: .pencil, color: black, width: PencilGrade.b2.width).tool)
        let hard = try XCTUnwrap(ToolPreset(ink: .pencil, color: black, width: PencilGrade.hb.width).tool)
        let sheet = UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: 2, opaque: true)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, press) in presses.enumerated() {
                let y = row * CGFloat(index)
                ("\(press)" as NSString).draw(at: CGPoint(x: 6, y: y + 4), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
                var x: CGFloat = 40
                for tool in [usual, hard] {
                    let line = PKDrawing(strokes: [TrialLine.stroke(of: tool, press: press)])
                    line.image(from: CGRect(x: 0, y: 50, width: 184, height: row), scale: 2).draw(at: CGPoint(x: x, y: y))
                    x += 190
                }
                for grade in PencilGrade.allCases {
                    let patch = PKDrawing(strokes: [GradePatch.stroke(of: grade, color: black, press: press)])
                    patch.image(from: CGRect(origin: .zero, size: GradePatch.size), scale: 2).draw(at: CGPoint(x: x, y: y + 18))
                    x += 62
                }
            }
        }
        try XCTUnwrap(sheet.jpegData(compressionQuality: 0.92)).write(to: URL(filePath: folder).appending(path: "pafta-kursun.jpg"))
    }

    /// The tray at the foot and the options of every kind, by day and by night, to be looked at.
    func testASheetOfPensToLookAt() throws {
        guard ProcessInfo.processInfo.environment["TUR_CIKTI"] != nil else { throw XCTSkip("no folder for the pictures") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for night in [false, true] {
            let toolbox = Toolbox(defaults: nil), ids = toolbox.shelf.usable.map(\.id)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1360, height: 860)
            // The app dresses its windows in its own appearance, so the night is put on what stands in this one.
            func show(_ sheet: some View) {
                let host = UIHostingController(rootView: sheet.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.desk))
                host.overrideUserInterfaceStyle = night ? .dark : .light
                window.rootViewController = host
            }
            show(HStack(alignment: .top, spacing: 12) {
                ForEach(ids, id: \.self) { id in
                    PenOptions(id: id, toolbox: toolbox, onDark: false, turned: night) {}.background(Color.surface)
                }
            })
            window.isHidden = false
            addTeardownBlock { @MainActor in window.isHidden = true }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
            keepPicture(of: window, named: night ? "pafta-kalem-koyu" : "pafta-kalem")
            show(HStack(alignment: .top, spacing: 12) {
                PenCase(toolbox: toolbox, onDark: false, turned: false) {}.background(Color.surface)
                PenCase(toolbox: toolbox, onDark: false, turned: night) {}.background(Color.surface)
                PenCase(toolbox: toolbox, onDark: true, turned: false) {}.background(Color.surface)
            })
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
            keepPicture(of: window, named: night ? "pafta-kutu-koyu" : "pafta-kutu")
        }
    }
}

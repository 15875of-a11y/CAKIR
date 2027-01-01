import UIKit
import PencilKit

extension EditorSession {
    // MARK: Making stickers

    /// What the lasso caught, as a sticker to be made. When all of it is on one page, the piece of the page it is on comes with it.
    func inkSticker() async -> StickerDraft? {
        guard let canvas, let ink = canvas.caughtInk() else { return nil }
        var draft = StickerDraft(ink: ink)
        let pieces = canvas.selectedInkByPage()
        guard pieces.count == 1, let piece = pieces.first, let page = document.pages.first(where: { $0.id == piece.pageID }) else { return draft }
        let whole = await document.ink(page.id), assets = document.package.assetsDirectory
        let region = CardClipping.fitted(piece.ink.bounds.insetBy(dx: -8, dy: -8), to: page)
        draft.picture = await Task.detached(priority: .userInitiated) {
            CardClipping.image(of: page, ink: whole, assets: assets, region: region, scale: 3)
        }.value
        draft.width = region.width
        return draft
    }

    /// A picture on the page as a sticker to be made, as much of it as shows.
    func pictureSticker(_ item: PageItem) async -> StickerDraft? {
        guard let file = item.assetFile else { return nil }
        let assets = document.package.assetsDirectory, crop = item.crop
        let image = await Task.detached(priority: .userInitiated) {
            PageItemRenderer.image(file, assets: assets, crop: crop, cached: false).map { UIImage(cgImage: $0) }
        }.value
        return image.map { StickerDraft(picture: $0, width: item.size.width) }
    }

    // MARK: Placing them

    /// Places one of the user's own stickers, as wide as it was written when that is known. The notebook keeps its own copy,
    /// and one copy serves every placement.
    func addSticker(_ sticker: CustomSticker, width: CGFloat? = nil, clearInk: Bool = false, onPage index: Int? = nil, at point: CGPoint? = nil) async throws {
        let index = index ?? currentPage
        guard document.pages.indices.contains(index) else { return }
        let placed = document.pages.lazy.filter(\.hasItems).flatMap(\.items).first { $0.source == sticker.id && $0.assetFile != nil }
        var file = placed?.assetFile, night = placed?.nightFile, shape = placed?.cropped(to: nil).size
        if [file, night].compactMap({ $0 }).contains(where: { !FileManager.default.fileExists(atPath: document.package.assetURL($0).path(percentEncoded: false)) }) {
            (file, night) = (nil, nil)
        }
        if file == nil {
            let copy = try await Task.detached(priority: .userInitiated) { try StickerMaking.copy(of: sticker, clearInk: clearInk) }.value
            file = try await document.package.writeAsset(copy.png, ext: "png")
            if let dark = copy.night { night = try await document.package.writeAsset(dark, ext: "png") }
            shape = copy.size
        }
        guard let file, let shape, document.pages.indices.contains(index) else { return }
        addItem(.image(file: file), size: Self.stickerSize(shape, width: width, on: document.pages[index].sheetSize), onPage: index, at: point,
                source: sticker.id, night: night)
    }

    /// As wide as asked, up to most of the page; without a width, small enough to sit beside writing.
    static func stickerSize(_ shape: CGSize, width: CGFloat?, on page: CGSize) -> CGSize {
        guard shape.width > 0, shape.height > 0 else { return CGSize(width: 150, height: 150) }
        let fit = if let width {
            min(max(width, PageItem.minimumSide) / shape.width, page.width * 0.85 / shape.width, page.height * 0.85 / shape.height)
        } else {
            min(150, page.width * 0.4) / max(shape.width, shape.height)
        }
        return CGSize(width: (shape.width * fit).rounded(), height: (shape.height * fit).rounded())
    }

    /// Puts a sticker made from ink back on the page as ink, caught by the lasso so it can be moved, recoloured and written on.
    /// False when it has none, or the page can't be written on.
    func placeInk(of sticker: CustomSticker) async -> Bool {
        let ink = await Task.detached(priority: .userInitiated) { StickerMaking.ink(of: sticker) }.value
        guard let ink else { return false }
        return canvas?.placeInk(ink, at: nil, actionName: String(localized: "Add Sticker as Ink")) ?? false
    }
}

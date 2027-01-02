import SwiftUI

/// A piece cut out of a page as a picture, waiting to be told where it goes.
struct PageCut: Identifiable {
    let id = UUID()
    let picture: UIImage
    /// As wide as it was on its page, in page points.
    let width: CGFloat

    /// The area a drag took in, whichever way it went.
    static func area(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// Nothing smaller than this is cut: it was a slip of the hand.
    static let least: CGFloat = 14
}

extension EditorSession {
    /// Cuts an area out of a page as it looks, with the ink and what is placed on it, and asks what to do with it. The strip goes
    /// away with it, so the pen writes again.
    func cut(_ area: CGRect, ofPage id: UUID) {
        guard area.width >= PageCut.least, area.height >= PageCut.least, let page = document.pages.first(where: { $0.id == id }) else { return }
        let region = area.intersection(CGRect(origin: .zero, size: page.size)).integral, assets = document.package.assetsDirectory
        guard !region.isNull, region.width >= PageCut.least, region.height >= PageCut.least else { return }
        document.perform {
            let ink = await self.document.ink(id)
            let picture = await Task.detached(priority: .userInitiated) {
                CardClipping.image(of: page, ink: ink, assets: assets, region: region, scale: 3)
            }.value
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.pageCut = PageCut(picture: picture, width: region.width)
            Toolbox.shared.setStrip(.cut, out: false)
        }
    }

    /// Puts a cut on the page being shown, as large as it was where it came from.
    func place(_ cut: PageCut) async throws {
        let picture = try await Task.detached(priority: .userInitiated) { try PhotoImport.picture(cut.picture) }.value
        let file = try await document.package.writeAsset(picture.data, ext: picture.ext)
        guard document.pages.indices.contains(currentPage) else { return }
        addItem(.image(file: file), size: Self.stickerSize(picture.size, width: cut.width, on: document.pages[currentPage].sheetSize))
    }
}

/// What was cut out, and where it can go.
struct CutSheet: View {
    enum Use { case sticker, page }

    let cut: PageCut
    let use: (Use) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isSharing = false

    var body: some View {
        NavigationStack {
            Group {
                if textSize.isAccessibilitySize {
                    ScrollView { VStack(spacing: Space.x5) { picture.frame(maxHeight: 300); uses }.padding(Space.x5) }
                } else {
                    // The picture has what room the buttons leave, so they are in sight however low the sheet stands.
                    VStack(spacing: Space.x5) { picture; uses }.padding(Space.x5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surface)
            .navigationTitle("Cut Out")
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar { CancelToolbarItem { dismiss() } }
        }
        .accessibilityIdentifier("cut.sheet")
        .sheet(isPresented: $isSharing) { ShareSheet(items: [cut.picture]).presentationCornerRadius(Radius.sheet).appModels() }
    }

    private var picture: some View {
        Image(uiImage: cut.picture)
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle.bar)
            .overlay { RoundedRectangle.bar.strokeBorder(Color.hairline, lineWidth: 1) }
            .frame(maxWidth: 520, maxHeight: .infinity)
            .accessibilityLabel(Text("The piece you cut out"))
    }

    private var uses: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 200 : 116), spacing: Space.x3)], spacing: Space.x3) {
            tile("Add to My Stickers", symbol: "seal", id: "cut.sticker") { use(.sticker) }
            tile("Place on Page", symbol: "plus.square.on.square", id: "cut.page") { use(.page) }
            tile("Copy", symbol: "doc.on.doc", id: "cut.copy") {
                UIPasteboard.general.image = cut.picture
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AccessibilityNotification.Announcement(String(localized: "Copied")).post()
                dismiss()
            }
            tile("Share…", symbol: "square.and.arrow.up", id: "cut.share") { isSharing = true }
        }
    }

    private func tile(_ title: LocalizedStringKey, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Space.x2) {
                Image(systemName: symbol).font(.title3.weight(.medium)).frame(height: 26).foregroundStyle(Color.accentColor)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .padding(.horizontal, Space.x2)
            .background(Color.paper, in: RoundedRectangle.bar)
            .overlay { RoundedRectangle.bar.strokeBorder(Color.hairline, lineWidth: 1) }
            .contentShape(Rectangle())
            .contentShape(.hoverEffect, RoundedRectangle.bar)
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityIdentifier(id)
    }
}

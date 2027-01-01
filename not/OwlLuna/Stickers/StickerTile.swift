import SwiftUI

/// Small pictures of the user's own stickers, each read from its file once.
@MainActor
enum StickerThumbs {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()
    private static let side: CGFloat = 480

    static func kept(_ sticker: CustomSticker) -> UIImage? { cache.object(forKey: sticker.id as NSString) }

    static func forget(_ sticker: CustomSticker) { cache.removeObject(forKey: sticker.id as NSString) }

    static func image(_ sticker: CustomSticker) async -> UIImage? {
        if let kept = kept(sticker) { return kept }
        let url = sticker.url, side = side
        let small = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let whole = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return nil }
            let shrink = min(1, side / max(whole.size.width, whole.size.height, 1))
            return whole.preparingThumbnail(of: CGSize(width: whole.size.width * shrink, height: whole.size.height * shrink)) ?? whole
        }.value
        if let small { cache.setObject(small, forKey: sticker.id as NSString) }
        return small
    }
}

struct OwnStickerImage: View {
    let sticker: CustomSticker
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image ?? StickerThumbs.kept(sticker) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .task(id: sticker.id) { image = await StickerThumbs.image(sticker) }
        .accessibilityHidden(true)
    }
}

/// What a sticker is shown on: light as paper by day and by night, since most ink is dark, or dark for ink that is light.
struct StickerGround: View {
    var isDark = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle.bar
            .fill(Color(hex: isDark ? 0x1A2238 : scheme == .dark ? 0xEAE7DF : 0xFBFAF6))
            .overlay { RoundedRectangle.bar.strokeBorder(Color.hairline) }
    }
}

/// A sticker in the drawer: its picture on a tile, and its name under it where it has one.
struct StickerTile<Art: View>: View {
    var name = ""
    var isDark = false
    var height: CGFloat = 92
    @ViewBuilder var art: Art

    var body: some View {
        VStack(spacing: Space.x1) {
            art
                .padding(Space.x2)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background { StickerGround(isDark: isDark) }
            if !name.isEmpty {
                Text(name)
                    .font(.caption)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .contentShape(Rectangle())
        .contentShape(.hoverEffect, RoundedRectangle.bar)
    }
}

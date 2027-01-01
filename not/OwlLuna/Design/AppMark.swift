import SwiftUI

/// The app icon as a square tile, as Settings › About shows it.
struct AppMark: View {
    var body: some View {
        Image(AppIconChoice.night.previewName)
            .resizable()
            .interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(TileShape())
    }
}

/// The icon's corner: 22.5% of the side, continuous.
private struct TileShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: rect.width * 0.225, style: .continuous)
    }
}

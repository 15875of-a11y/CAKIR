import Foundation
import CoreGraphics

struct OwlLunaRGBA: Sendable, Hashable {
    var r, g, b, a: CGFloat

    init(hex: UInt32, alpha: CGFloat = 1) {
        r = CGFloat((hex >> 16) & 0xFF) / 255
        g = CGFloat((hex >> 8) & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
        a = alpha
    }

    init(white: CGFloat, alpha: CGFloat = 1) {
        r = white; g = white; b = white; a = alpha
    }

    var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

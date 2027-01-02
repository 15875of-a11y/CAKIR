import SwiftUI

/// How tall a drawer opens that things are picked from. Half the screen is plenty on an iPhone; the card an iPad shows
/// in its place is so low at half height that hardly more than one row of stickers would be in sight.
struct DrawerHeight: CustomPresentationDetent {
    static func height(in context: Context) -> CGFloat? {
        context.horizontalSizeClass == .regular ? min(context.maxDetentValue, 600) : context.maxDetentValue / 2
    }
}

extension PresentationDetent {
    static var drawer: PresentationDetent { .custom(DrawerHeight.self) }
}

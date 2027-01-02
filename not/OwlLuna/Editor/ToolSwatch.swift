import SwiftUI
import PencilKit

/// How pens' inks are shown in the tools, and the size of a tool's plate.
enum ToolSwatch {
    static let side: CGFloat = 32
    static let shape = RoundedRectangle.plate
    private static let dark = Color(red: PaperColor.midnight.rgb.0, green: PaperColor.midnight.rgb.1, blue: PaperColor.midnight.rgb.2)

    /// What a pen's ink is shown on: paper by day, a well as dark as the tray at night, Midnight's black on a page that writes light.
    static func paper(onDark: Bool, night: Bool = false) -> Color { onDark ? dark : night ? Color.well : Color.labelCream }

    /// The light rim that tells ink from the dark it is shown on at night.
    static func rim(_ contrast: ColorSchemeContrast) -> Color { Color.ink.opacity(contrast == .increased ? 0.9 : 0.55) }

    /// The edge of a pen's ink on its label: the light rim at night, a faint one on paper and on a dark page.
    static func labelRim(night: Bool, onDark: Bool, contrast: ColorSchemeContrast) -> Color {
        night ? rim(contrast) : (onDark ? Color.white : Color.labelInk).opacity(contrast == .increased ? 0.6 : 0.22)
    }

    /// The check on the pen in hand, standing `offset` out from the corner.
    static func inUseBadge(offset: CGFloat) -> some View {
        Image(systemName: "checkmark")
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(Color.onPrimaryCloth)
            .frame(width: 14, height: 14)
            .background(Color.primaryCloth, in: Circle())
            .offset(x: offset, y: offset)
    }

    /// The ink as it is on the page, as faint as the pen is set unless `solid` asks for it at full strength. At
    /// `night` a faint ink lies on a dark well, not on paper, so it is shown as pale as a page would make it. Where
    /// the page has `turned` dark, the well is what it is written on.
    static func ink(_ preset: ToolPreset, onDark: Bool, solid: Bool = false, night: Bool = false, turned: Bool = false) -> Color {
        if night, !onDark, !turned, !solid, preset.opacity < 1 { return onPaper(ToolPreset.uiColor(preset.tint), at: preset.opacity) }
        let color = solid ? ToolPreset.uiColor(preset.tint) : preset.uiColor
        return Color(uiColor: onDark || turned ? PKInkingTool.convertColor(color, from: .light, to: .dark) : color)
    }

    /// A colour as it shows on white paper at `opacity`, with nothing left to show through it.
    static func onPaper(_ color: UIColor, at opacity: Double) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let rest = 1 - opacity
        return Color(red: red * opacity + rest, green: green * opacity + rest, blue: blue * opacity + rest)
    }
}

/// Which way the tools of a tray point: up in one along the top or the foot, and in one at a side to the page.
struct TrayLean: Equatable {
    var isLying = false
    /// The page is on their left.
    var isToTheLeft = false
}

/// A pen standing in the tray with its foot cut off by the tray's edge, or lying so in an upright one. The one in hand stands out.
struct TrayPenStyle: ButtonStyle {
    let isInHand: Bool
    /// How far the one in hand stands out over the tray's edge.
    var out: CGFloat = 0
    var lean = TrayLean()
    var width = ToolTray.slot
    /// In a strip, which has no edge to stand out over, the one in hand lies on a plate with the lasso's frame.
    var isFramed = false

    /// How much lower the others stand: less where the one in hand has little room to stand out, or the tray would cut off their marks.
    private var step: CGFloat { out > 0 && out < 12 ? 9 : 12 }
    /// A button is this far inside the tray's edge, whose border is a point broad.
    private static let margin = (ToolTray.height - ToolTray.button) / 2

    /// A tool is drawn from its tip, when it is in hand, to the tray's far border.
    static func length(out: CGFloat) -> CGFloat { ToolTray.button + margin * 2 - 1 + out }

    func makeBody(configuration: Configuration) -> some View {
        Standing(label: configuration.label, drop: isInHand ? 0 : configuration.isPressed ? step - 5 : step, out: out, lean: lean, width: width,
                 isFramed: isFramed && isInHand)
    }

    private struct Standing<Label: View>: View {
        let label: Label
        let drop: CGFloat
        let out: CGFloat
        let lean: TrayLean
        let width: CGFloat
        let isFramed: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityShowBorders) private var showBorders

        var body: some View {
            let side = ToolTray.button, margin = TrayPenStyle.margin
            Color.clear
                .frame(width: side, height: side)
                .overlay {
                    label
                        .frame(width: width, height: TrayPenStyle.length(out: out))
                        .offset(y: drop - (1 + out) / 2)
                        .animation(Motion.adaptive(Motion.ribbon, reduceMotion: reduceMotion), value: drop)
                        .animation(Motion.adaptive(Motion.standard, reduceMotion: reduceMotion), value: out)
                }
                .overlay(alignment: .bottom) {
                    // Shade on the tool alone, where it goes down into the tray.
                    LinearGradient(colors: [.black.opacity(0), .black.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 11)
                        .offset(y: margin - 1)
                        .blendMode(.sourceAtop)
                }
                .compositingGroup()
                .clipShape(Stand(out: out + margin + 3, foot: margin - 1))
                .rotationEffect(.degrees(lean.isLying ? 90 : 0))
                // From one side to the other the tools turn by themselves; from the foot to a side the tray turns them.
                .animation(Motion.trayMove(reduceMotion: reduceMotion)) { $0.rotationEffect(.degrees(lean.isToTheLeft ? -180 : 0)) }
                .frame(width: lean.isLying ? side : width, height: lean.isLying ? width : side)
                .background {
                    if isFramed {
                        ToolSwatch.shape.fill(Color.well)
                            .overlay { ToolSwatch.shape.strokeBorder(Color.accentColor, lineWidth: 2) }
                            .padding(lean.isLying ? .vertical : .horizontal, 3)
                    } else if showBorders {
                        ToolSwatch.shape.fill(Color.well).padding(Space.x1)
                    }
                }
                .contentShape(Rectangle())
                .contentShape(.hoverEffect, RoundedRectangle.plate.inset(by: 1))
                .hoverEffect(.highlight)
        }
    }

    /// Shows a tool over the tray's edge, and cuts it off at the tray's far border.
    private struct Stand: Shape {
        let out: CGFloat
        let foot: CGFloat

        func path(in rect: CGRect) -> Path {
            Path(CGRect(x: rect.minX, y: rect.minY - out, width: rect.width, height: rect.height + out + foot))
        }
    }
}

/// A pen of the tray as it is drawn, in its ink as the page shows it, with its grade or a dot as broad as its line.
struct TrayPen: View {
    let preset: ToolPreset
    /// On Chalkboard the ink is as light as it is written there.
    var onDark = false
    /// On paper that Dark Mode shows dark it is as light as it is there.
    var turned = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    static let scale: CGFloat = 1.32

    var body: some View {
        let night = scheme == .dark, ink = ToolSwatch.ink(preset, onDark: onDark, solid: true, turned: turned)
        let edge = PenDrawing.edge(night: night, contrast: contrast), mark = PenMark(preset), kind = preset.inkType ?? .pen
        Canvas { context, size in
            PenDrawing(kind: kind, ink: ink, edge: edge, night: night, scale: Self.scale, mark: mark).draw(in: &context, size: size)
        }
        .shadow(color: .black.opacity(night ? 0.5 : 0.26), radius: 1.1, x: 0.8, y: 0.6)
        .accessibilityHidden(true)
    }
}

/// The eraser, drawn like the pens it stands beside.
struct TrayEraser: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark, edge = PenDrawing.edge(night: night, contrast: contrast)
        Canvas { context, size in
            PenDrawing.drawEraser(in: &context, size: size, scale: TrayPen.scale, edge: edge)
        }
        .shadow(color: .black.opacity(night ? 0.5 : 0.26), radius: 1.1, x: 0.8, y: 0.6)
        .accessibilityHidden(true)
    }
}

/// An icon in the tray. The tool in hand, and a helper that is on, wears the frame the pen in hand does.
struct TrayIconStyle: AppButtonStyle {
    var isOn = false
    var width = ToolTray.button
    /// Mustard, for a plate whose helpers are changing what the pen does.
    var mustard = false

    func look(_ configuration: ButtonStyleConfiguration) -> some View {
        Icon(configuration: configuration, isOn: isOn, width: width, mustard: mustard)
    }

    private struct Icon: View {
        let configuration: ButtonStyleConfiguration
        let isOn: Bool
        let width: CGFloat
        let mustard: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityShowBorders) private var showBorders

        var body: some View {
            configuration.label
                .labelStyle(.iconOnly)
                .font(.body.weight(.medium))
                .imageScale(.large)
                .foregroundStyle(mustard ? Color.onMustard : Color.ink)
                .opacity(isEnabled ? 1 : 0.35)
                .frame(width: ToolSwatch.side, height: ToolSwatch.side)
                .background {
                    if mustard {
                        ToolSwatch.shape.fill(Color.mustard).overlay { if configuration.isPressed { ToolSwatch.shape.fill(Color.black.opacity(0.12)) } }
                    } else if isOn || (configuration.isPressed && isEnabled) || showBorders {
                        ToolSwatch.shape.fill(Color.well)
                    }
                }
                .frame(width: width, height: ToolTray.button)
                .contentShape(Rectangle())
                .contentShape(.hoverEffect, RoundedRectangle.plate.inset(by: 1))
                .hoverEffect(.highlight)
                // Outside the hover effect, which lays a larger copy of what it is given over it and would draw the frame twice.
                .overlay {
                    if isOn {
                        ToolSwatch.shape.strokeBorder(Color.accentColor, lineWidth: 2)
                            .frame(width: ToolSwatch.side, height: ToolSwatch.side)
                            .allowsHitTesting(false)
                    }
                }
                // The tray stays one height; its options, opened from here, grow with the text size.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityShowsLargeContentViewer { configuration.label.labelStyle(.titleAndIcon) }
        }
    }
}

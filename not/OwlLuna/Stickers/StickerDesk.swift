import SwiftUI

/// The user's stickers and the rule cards, opened from the library to go over them away from any page.
struct StickerDesk: View {
    enum Part: String, CaseIterable, Identifiable {
        case mine, rules
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .mine: "My Stickers"
            case .rules: "Rule Cards"
            }
        }
    }

    @AppStorage("stickerdesk.part") private var part: Part = .mine
    @Environment(StickerLibrary.self) private var stickers
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                OwlLunaSegmentedPicker("Show", selection: $part, options: Part.allCases, identifier: { "stickerdesk.\($0.rawValue)" }) { Text($0.title) }
                    .padding(.horizontal, Space.x5)
                    .padding(.top, Space.x3)
                Group {
                    switch part {
                    case .mine: OwnStickerShelf(pick: nil)
                    case .rules: RuleCardShelf(pick: nil)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color.surface)
            .navigationTitle("Stickers and Rules")
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.buttonStyle(.owlLuna(.primary, inBar: true)).accessibilityIdentifier("stickerdesk.done")
                }
                .boardBackground()
            }
        }
        .task { await stickers.load() }
    }
}

/// Rule cards one after another, as large as they go.
struct RuleCardViewer: View {
    let list: [RuleCard]
    let pick: ((StickerPick) -> Void)?
    @State private var shown: String
    @Environment(\.dismiss) private var dismiss

    init(list: [RuleCard], start: RuleCard, pick: ((StickerPick) -> Void)? = nil) {
        self.list = list
        self.pick = pick
        _shown = State(initialValue: start.id)
    }

    private var card: RuleCard? { list.first { $0.id == shown } }

    var body: some View {
        LargePager(title: card?.title ?? "", list: list, shown: $shown) { LargeRuleCard(card: $0) } place: {
            if let pick {
                Button("Add to Page") {
                    guard let card else { return }
                    dismiss()
                    pick(.art(.ready(.rule(card))))
                }
                .buttonStyle(.owlLuna(.primary, inBar: true))
                .accessibilityIdentifier("sticker.viewer.add")
            }
        }
    }
}

/// A rule card drawn for the room there is, so its type stays sharp.
private struct LargeRuleCard: View {
    let card: RuleCard
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { room in
            let shape = card.size
            let width = max(min(room.size.width - 2 * Space.x3, (room.size.height - 2 * Space.x3) * shape.width / max(shape.height, 1), 620), 80)
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear }
            }
            .frame(width: width, height: width * shape.height / shape.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: "\(card.id) \(Int(width))") {
                let card = card, scale = scale
                image = await Task.detached(priority: .userInitiated) { PlacedArt.ready(.rule(card)).image(width: width, scale: scale) }.value
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: ([card.title] + card.lines).joined(separator: ". ")))
        .accessibilityIdentifier("sticker.viewer.card")
    }
}

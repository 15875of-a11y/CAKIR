import SwiftUI
import PhotosUI

/// What was picked in the drawer, to go on the page.
enum StickerPick {
    case art(PlacedArt)
    /// One of the user's own, as wide as it was written when that is known.
    case own(CustomSticker, width: CGFloat?, clearInk: Bool)
    /// One of the user's own as ink, to be written on and recoloured.
    case ink(CustomSticker)
}

/// Everything there is to put on a page, one kind at a time: the user's own stickers by category, rule cards, notes, axes,
/// tables, figures and trimmings. Picking one places it and closes the drawer.
struct ElementsDrawer: View {
    enum Section: String, CaseIterable, Identifiable {
        case recent, mine, rules, notes, graphs, tables, figures, extras
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .recent: "Recently Used"
            case .mine: "My Stickers"
            case .rules: "Rule Cards"
            case .notes: "Sticky Notes"
            case .graphs: "Axes and Graphs"
            case .tables: "Tables"
            case .figures: "Figures"
            case .extras: "Trimmings"
            }
        }

        /// Under its symbol in the strip, where there is little room.
        var shortTitle: LocalizedStringKey {
            switch self {
            case .recent: "Recents"
            case .mine: "Mine"
            case .rules: "Rules"
            case .notes: "Notes"
            case .graphs: "Graphs"
            case .tables: "Tables"
            case .figures: "Figures"
            case .extras: "Trims"
            }
        }

        var symbol: String {
            switch self {
            case .recent: "clock"
            case .mine: "seal"
            case .rules: "text.book.closed"
            case .notes: "note.text"
            case .graphs: "chart.xyaxis.line"
            case .tables: "tablecells"
            case .figures: "triangle"
            case .extras: "sparkles"
            }
        }
    }

    let onPick: (StickerPick) -> Void
    @Environment(StickerLibrary.self) private var stickers
    @Environment(\.dismiss) private var dismiss
    @AppStorage("elements.section") private var section: Section = .mine
    /// Symbols of different heights stand in line over their names.
    @ScaledMetric(relativeTo: .body) private var symbolHeight: CGFloat = 22

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                shown.frame(maxWidth: .infinity, maxHeight: .infinity)
                strip
            }
            .background(Color.surface)
            .navigationTitle(section.title)
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar { CancelToolbarItem { dismiss() } }
        }
        .task { await stickers.load() }
    }

    @ViewBuilder
    private var shown: some View {
        switch section {
        case .recent: RecentShelf(pick: pick)
        case .mine: OwnStickerShelf(pick: pick)
        case .rules: RuleCardShelf(pick: pick)
        case .notes: ArtShelf(groups: [ArtGroup(art: Sticker.Family.paper.stickers.map(PlacedArt.sticker))],
                              hint: "They sit under your ink, so you can write on them. Touch and hold one on the page to move, resize or remove it.", pick: pick)
        case .graphs: GraphShelf(pick: pick)
        case .tables: TableShelf(pick: pick)
        case .figures: ArtShelf(groups: ReadyFigure.Family.allCases.map { family in
            ArtGroup(title: family.displayName, art: family.figures.map { .ready(.figure($0)) })
        }, pick: pick)
        case .extras: ArtShelf(groups: [Sticker.Family.doodles, .marks, .stamps].map { family in
            ArtGroup(title: family.displayName, art: family.stickers.map(PlacedArt.sticker))
        }, pick: pick)
        }
    }

    private func pick(_ pick: StickerPick) {
        switch pick {
        case .art(let art): stickers.noteUse(.art(art.name))
        case .own(let sticker, _, _), .ink(let sticker): stickers.noteUse(.own(sticker.id))
        }
        onPick(pick)
        dismiss()
    }

    /// The kinds, along the foot of the drawer.
    private var strip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                ForEach(Section.allCases) { item in
                    Button { section = item } label: {
                        VStack(spacing: 3) {
                            Image(systemName: item.symbol).font(.body.weight(.medium)).frame(height: symbolHeight)
                            Text(item.shortTitle).font(.caption2.weight(item == section ? .semibold : .regular)).lineLimit(1)
                        }
                        .foregroundStyle(item == section ? Color.accentColor : Color.textSecondary)
                        .padding(.horizontal, Space.x2)
                        .frame(minWidth: 66, minHeight: 50)
                        .background { if item == section { RoundedRectangle.bar.fill(Color.accentColor.opacity(0.14)) } }
                        .contentShape(Rectangle())
                        .contentShape(.hoverEffect, RoundedRectangle.bar)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityAddTraits(item == section ? .isSelected : [])
                    .accessibilityIdentifier("sticker.section.\(item.rawValue)")
                }
            }
            .padding(.horizontal, Space.x3)
            .padding(.vertical, Space.x2)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity)
        .background(Color.surface)
        .overlay(alignment: .top) { Color.hairline.frame(height: 1) }
    }
}

// MARK: Ready-made art

struct ArtGroup: Identifiable {
    var title = ""
    let art: [PlacedArt]
    var id: String { title + (art.first?.name ?? "") }
}

/// Pictures of ready-made art, each drawn once.
@MainActor
enum ArtThumbs {
    private static let cache = NSCache<NSString, UIImage>()

    static func kept(_ art: PlacedArt) -> UIImage? { cache.object(forKey: art.name as NSString) }

    static func image(_ art: PlacedArt, scale: CGFloat) async -> UIImage {
        if let kept = kept(art) { return kept }
        let shape = art.defaultSize, width = shape.width > shape.height * 1.5 ? 260 : 170 as CGFloat
        let drawn = await Task.detached(priority: .userInitiated) { art.image(width: width, scale: scale) }.value
        cache.setObject(drawn, forKey: art.name as NSString)
        return drawn
    }
}

struct ArtImage: View {
    let art: PlacedArt
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Group {
            if let image = image ?? ArtThumbs.kept(art) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .task(id: art.name) { image = await ArtThumbs.image(art, scale: scale) }
        .accessibilityHidden(true)
    }
}

struct ArtTile: View {
    let art: PlacedArt
    var height: CGFloat = 92
    var showsName = false
    let pick: (StickerPick) -> Void

    var body: some View {
        Button { pick(.art(art)) } label: {
            StickerTile(name: showsName ? art.displayName : "", height: height) { ArtImage(art: art) }
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityLabel(Text(art.displayName))
        .accessibilityHint(Text("Adds this sticker to the page"))
        .accessibilityIdentifier("sticker.\(art.name)")
    }
}

@MainActor
func shelfHeading(_ title: String) -> some View {
    Text(title).metaStyle(.footnote).accessibilityAddTraits(.isHeader)
}

/// A shelf of ready-made art, in groups.
struct ArtShelf: View {
    let groups: [ArtGroup]
    var hint: LocalizedStringKey?
    var showsNames = false
    let pick: (StickerPick) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.x5) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: Space.x2) {
                        if !group.title.isEmpty { shelfHeading(group.title) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.x3)], spacing: Space.x3) {
                            ForEach(group.art) { ArtTile(art: $0, showsName: showsNames, pick: pick) }
                        }
                    }
                }
                if let hint { Text(hint).font(.footnote).foregroundStyle(Color.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.x5)
        }
        .accessibilityIdentifier("sticker.drawer")
    }
}

/// What was placed last, of every kind.
private struct RecentShelf: View {
    let pick: (StickerPick) -> Void
    @Environment(StickerLibrary.self) private var stickers

    private enum Used: Identifiable {
        case own(CustomSticker), art(PlacedArt)
        var id: String {
            switch self {
            case .own(let sticker): "own:\(sticker.id)"
            case .art(let art): "art:\(art.name)"
            }
        }
    }

    private var used: [Used] {
        stickers.book.recent.compactMap { ref in
            switch ref {
            case .own(let id): stickers.sticker(id).map(Used.own)
            case .art(let name): PlacedArt(name).map(Used.art)
            }
        }
    }

    var body: some View {
        if used.isEmpty {
            EmptyDrawer(symbol: "clock", title: "Nothing used yet", text: "What you put on your pages gathers here, so the next time it is one tap away.")
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Space.x3)], spacing: Space.x3) {
                    ForEach(used) { item in
                        switch item {
                        case .own(let sticker): OwnStickerTile(sticker: sticker, pick: pick)
                        case .art(let art): ArtTile(art: art, height: 110, showsName: true, pick: pick)
                        }
                    }
                }
                .padding(Space.x5)
            }
            .accessibilityIdentifier("sticker.drawer")
        }
    }
}

struct EmptyDrawer: View {
    let symbol: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        VStack(spacing: Space.x3) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(Color.ink)
            Text(text).font(.subheadline).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .padding(Space.x6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Rules, graphs, tables

/// The rule cards of one lesson, or those that hold what is looked for. Without a page to put one on, a tap opens it large.
struct RuleCardShelf: View {
    let pick: ((StickerPick) -> Void)?
    @AppStorage("elements.lesson") private var lesson: RuleLesson = .maths
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var viewing: RuleCard?

    private var cards: [RuleCard] {
        query.trimmingCharacters(in: .whitespaces).isEmpty ? RuleCard.all.filter { $0.lesson == lesson } : RuleCard.all.filter { $0.matches(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            OwlLunaSearchField(prompt: "Search the rules", text: $query, identifier: "sticker.rules.search", focus: $searching) { EmptyView() }
                .padding(.horizontal, Space.x5)
                .padding(.top, Space.x3)
            ScrollView(.horizontal) {
                HStack(spacing: Space.x1) {
                    ForEach(RuleLesson.allCases) { item in
                        TagChipButton(name: item.displayName, isChosen: query.isEmpty && item == lesson) { query = ""; lesson = item }
                            .accessibilityIdentifier("sticker.lesson.\(item.rawValue)")
                    }
                }
                .padding(.horizontal, Space.x5)
            }
            .scrollIndicators(.hidden)
            .padding(.vertical, Space.x1)
            if cards.isEmpty {
                EmptyDrawer(symbol: "magnifyingglass", title: "No rule found", text: "Try another word, such as derivative or Ohm.")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Space.x3, alignment: .top)], spacing: Space.x3) {
                        ForEach(cards) { card in
                            Button { if let pick { pick(.art(.ready(.rule(card)))) } else { viewing = card } } label: {
                                ArtImage(art: .ready(.rule(card)))
                                    .aspectRatio(card.size.width / card.size.height, contentMode: .fit)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.lift)
                            .heldMenu(Text(card.title)) {
                                if let pick { Button { pick(.art(.ready(.rule(card)))) } label: { Label("Add to Page", systemImage: "plus.square") } }
                                Button { viewing = card } label: { Label("View Large", systemImage: "arrow.up.left.and.arrow.down.right") }
                            }
                            .accessibilityLabel(Text(card.title))
                            .accessibilityHint(pick == nil ? Text("Opens this card large") : Text("Adds this card to the page"))
                            .accessibilityIdentifier("sticker.rule.\(card.id)")
                        }
                    }
                    .padding(.horizontal, Space.x5)
                    .padding(.vertical, Space.x2)
                }
                .scrollDismissesKeyboard(.immediately)
                .accessibilityIdentifier("sticker.drawer")
            }
        }
        .sheet(item: $viewing) { card in
            RuleCardViewer(list: cards, start: card, pick: pick)
                .presentationCornerRadius(Radius.sheet)
                .presentationBackground(Color.surface)
                .presentationSizing(.page)
                .appModels()
        }
    }
}

/// A function to draw, then the empty axes and the graphs used most.
private struct GraphShelf: View {
    let pick: (StickerPick) -> Void
    @AppStorage("elements.function") private var formula = ""
    @State private var reach = 5
    @FocusState private var typing: Bool
    @Environment(\.displayScale) private var scale

    private var plot: FunctionPlot? { FunctionPlot(formula: formula, reach: reach) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.x5) {
                maker
                group(String(localized: "Empty Axes"), ReadyGraph.axesShelf.map { .ready(.graph($0)) })
                group(String(localized: "Ready Graphs"), ReadyGraph.functions.map { .ready(.plot($0)) })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.x5)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("sticker.drawer")
    }

    private var maker: some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            shelfHeading(String(localized: "Draw a Function"))
            HStack(alignment: .top, spacing: Space.x4) {
                VStack(alignment: .leading, spacing: Space.x3) {
                    HStack(spacing: Space.x2) {
                        Text(verbatim: "y =").font(.body.weight(.semibold)).foregroundStyle(Color.ink)
                        TextField("Function", text: $formula, prompt: Text(verbatim: "x^2 - 4").foregroundStyle(Color.textSecondary))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit(place)
                            .accessibilityLabel(Text("Function of x"))
                            .accessibilityIdentifier("sticker.function")
                            .padding(.vertical, Space.x2)
                            .owlLunaField(focused: typing) { typing = true }
                    }
                    OwlLunaSegmentedPicker("Axis Length", selection: $reach, options: FunctionPlot.reaches, padding: Space.x2) { Text(verbatim: "±\($0)") }
                    Text("Write it as you would by hand: 2x+1, x^2, |x|, √x, sin2x, log2(x), 1/x")
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                    Button("Add Graph", action: place)
                        .buttonStyle(.owlLuna(.primary))
                        .disabled(plot == nil)
                        .accessibilityIdentifier("sticker.function.add")
                }
                Group {
                    if let plot {
                        Image(uiImage: PlacedArt.ready(.plot(plot)).image(width: 170, scale: scale)).resizable().scaledToFit()
                    } else {
                        ArtImage(art: .ready(.graph(.axesGrid))).opacity(0.5)
                    }
                }
                .padding(Space.x1)
                .frame(width: 170, height: 170)
                .background { StickerGround() }
                .accessibilityHidden(true)
            }
        }
    }

    private func place() { if let plot { pick(.art(.ready(.plot(plot)))) } }

    private func group(_ title: String, _ art: [PlacedArt]) -> some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            shelfHeading(title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: Space.x3)], spacing: Space.x3) {
                ForEach(art) { ArtTile(art: $0, height: 118, showsName: true, pick: pick) }
            }
        }
    }
}

/// A table of any size, then the ones used most and the sign tables.
private struct TableShelf: View {
    let pick: (StickerPick) -> Void
    @AppStorage("elements.columns") private var columns = 4
    @AppStorage("elements.rows") private var rows = 4
    @Environment(\.displayScale) private var scale

    private var art: PlacedArt { .ready(.table(columns: columns, rows: rows)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.x5) {
                VStack(alignment: .leading, spacing: Space.x2) {
                    shelfHeading(String(localized: "Your Own Table"))
                    HStack(alignment: .top, spacing: Space.x4) {
                        VStack(alignment: .leading, spacing: Space.x3) {
                            Stepper(value: $columns, in: ReadyArt.tableColumns) { Text("\(columns) columns").foregroundStyle(Color.ink) }
                                .accessibilityIdentifier("sticker.table.columns")
                            Stepper(value: $rows, in: ReadyArt.tableRows) { Text("\(rows) rows").foregroundStyle(Color.ink) }
                                .accessibilityIdentifier("sticker.table.rows")
                            Button("Add Table") { pick(.art(art)) }
                                .buttonStyle(.owlLuna(.primary))
                                .accessibilityIdentifier("sticker.table.add")
                        }
                        Image(uiImage: art.image(width: 170, scale: scale))
                            .resizable()
                            .scaledToFit()
                            .padding(Space.x2)
                            .frame(width: 170, height: 150)
                            .background { StickerGround() }
                            .accessibilityHidden(true)
                    }
                }
                group(String(localized: "Ready Tables"), [(2, 4), (3, 3), (3, 6), (5, 4), (4, 8), (7, 6)].map { .ready(.table(columns: $0.0, rows: $0.1)) })
                group(String(localized: "Sign Tables"), ReadyGraph.signShelf.map { .ready(.graph($0)) })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.x5)
        }
        .accessibilityIdentifier("sticker.drawer")
    }

    private func group(_ title: String, _ art: [PlacedArt]) -> some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            shelfHeading(title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: Space.x3)], spacing: Space.x3) {
                ForEach(art) { ArtTile(art: $0, height: 104, showsName: true, pick: pick) }
            }
        }
    }
}

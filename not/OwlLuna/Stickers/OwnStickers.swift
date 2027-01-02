import SwiftUI
import PhotosUI

extension StickerLibrary {
    /// How one of the user's own goes on a page: at the size it was written, and drawn again for dark paper when it is bare ink.
    func placing(_ sticker: CustomSticker) -> StickerPick { .own(sticker, width: width(of: sticker), clearInk: isClearInk(sticker)) }
}

/// One of the user's own stickers on its tile, with its name when it has one.
struct OwnStickerTile: View {
    let sticker: CustomSticker
    var height: CGFloat = 110
    var hint: LocalizedStringKey = "Adds this sticker to the page"
    let pick: (StickerPick) -> Void
    @Environment(StickerLibrary.self) private var stickers

    var body: some View {
        Button { pick(stickers.placing(sticker)) } label: {
            StickerTile(name: stickers.book.entries[sticker.id]?.name ?? "", isDark: stickers.isLight(sticker), height: height) {
                OwnStickerImage(sticker: sticker)
            }
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityLabel(Text(stickers.title(of: sticker)))
        .accessibilityHint(Text(hint))
    }
}

/// The user's own stickers, one category at a time. With `pick`, a tap puts one on the page; without it, a tap opens it large,
/// for going over the rules away from a notebook.
struct OwnStickerShelf: View {
    var pick: ((StickerPick) -> Void)?
    @Environment(StickerLibrary.self) private var stickers
    /// A category's id, `loose` for the ones in none, or empty for all.
    @AppStorage("elements.category") private var chosen = ""
    @State private var query = ""
    @State private var pickingPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var isAdding = false
    @State private var draft: StickerDraft?
    @State private var viewing: CustomSticker?
    @State private var renaming: CustomSticker?
    @State private var newName = ""
    @State private var deleting: CustomSticker?
    @State private var editingCategories = false
    @State private var sharing: SharedStickerFile?
    @State private var failure: String?
    @FocusState private var searching: Bool
    /// How wide a sticker's tile is at least: wider for larger text, which names it.
    @ScaledMetric(relativeTo: .caption) private var tileWidth: CGFloat = 128

    private static let loose = "loose"

    private var shelf: StickerLibrary.Shelf {
        if chosen == Self.loose { return .loose }
        if let id = UUID(uuidString: chosen), stickers.book.category(id) != nil { return .category(id) }
        return .all
    }

    private var category: UUID? {
        if case .category(let id) = shelf { id } else { nil }
    }

    private var list: [CustomSticker] { stickers.list(shelf, matching: query) }

    var body: some View {
        sheets(
            VStack(spacing: 0) {
                if !stickers.stickers.isEmpty {
                    OwlLunaSearchField(prompt: "Search your stickers", text: $query, identifier: "sticker.search", focus: $searching) { EmptyView() }
                        .padding(.horizontal, Space.x5)
                        .padding(.top, Space.x3)
                }
                categories
                content
            }
        )
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, maxSelectionCount: 30, selectionBehavior: .ordered, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            Task { await take(items) }
        }
    }

    private func sheets<Content: View>(_ content: Content) -> some View {
        content
            .sheet(item: $draft) { draft in
                StickerSheet(draft: draft).presentationCornerRadius(Radius.sheet).presentationBackground(Color.surface).appModels()
            }
            .sheet(item: $viewing) { sticker in
                StickerViewer(list: list.contains(sticker) ? list : [sticker], start: sticker, pick: pick)
                    .presentationCornerRadius(Radius.sheet)
                    .presentationBackground(Color.surface)
                    .presentationSizing(.page)
                    .appModels()
            }
            .sheet(isPresented: $editingCategories) {
                StickerCategoriesSheet()
                    .presentationCornerRadius(Radius.sheet)
                    .presentationBackground(Color.surface)
                    .presentationDetents([.drawer, .large])
                    .appModels()
            }
            .sheet(item: $sharing) { file in ShareSheet(items: [file.url]).presentationCornerRadius(Radius.sheet).appModels() }
            .notice("Rename Sticker", isPresented: Binding(isPresent: $renaming)) {
                TextField("Name", text: $newName)
            } actions: {
                Button("Cancel", role: .cancel) {}
                Button("Save") { if let renaming { stickers.rename(renaming, to: newName) } }
            }
            .notice("Delete this sticker?", isPresented: Binding(isPresent: $deleting),
                    message: Text("Pages that already carry it keep their own copy.")) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { if let deleting { stickers.remove(deleting) } }
            }
            .notice("Something went wrong", message: $failure)
    }

    // MARK: Categories

    private var categories: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.x1) {
                TagChipButton(name: String(localized: "All"), isChosen: shelf == .all) { chosen = "" }
                    .accessibilityIdentifier("sticker.filter.all")
                ForEach(stickers.book.categories) { item in
                    TagChipButton(name: item.name, isChosen: shelf == .category(item.id)) { chosen = item.id.uuidString }
                        .accessibilityIdentifier("sticker.filter.\(item.name)")
                }
                if hasLoose {
                    TagChipButton(name: String(localized: "No Category"), isChosen: shelf == .loose) { chosen = Self.loose }
                        .accessibilityIdentifier("sticker.filter.loose")
                }
                TagChipButton(name: String(localized: "Edit Categories"), symbol: "slider.horizontal.3") { editingCategories = true }
                    .accessibilityIdentifier("sticker.categories")
            }
            .padding(.horizontal, Space.x5)
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, Space.x1)
    }

    private var hasLoose: Bool { shelf == .loose || stickers.stickers.contains { stickers.book.category(of: $0.id) == nil } }

    // MARK: Stickers

    @ViewBuilder
    private var content: some View {
        if !stickers.isLoaded {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: Space.x4) {
                    if list.isEmpty { nothing }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: min(tileWidth, 260)), spacing: Space.x3, alignment: .top)], spacing: Space.x3) {
                        if query.isEmpty { photoTile }
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, sticker in
                            tile(sticker).accessibilityIdentifier("sticker.mine.\(index + 1)")
                        }
                    }
                }
                .padding(.horizontal, Space.x5)
                .padding(.vertical, Space.x2)
            }
            .scrollDismissesKeyboard(.immediately)
            .accessibilityIdentifier("sticker.drawer")
        }
    }

    @ViewBuilder
    private var nothing: some View {
        if !query.isEmpty {
            EmptyDrawer(symbol: "magnifyingglass", title: "No sticker found", text: "Names, categories and the handwriting on the stickers are searched.")
        } else if stickers.stickers.isEmpty {
            EmptyDrawer(symbol: "lasso.badge.sparkles", title: "Turn your handwriting into stickers",
                       text: "Circle a formula, a drawing or a solution with the lasso, then tap Make Sticker. It waits here in its category, ready for every page.")
        } else {
            EmptyDrawer(symbol: "tray", title: "This category is empty", text: "Choose it when you make a sticker, or move one here by holding it.")
        }
    }

    private func tile(_ sticker: CustomSticker) -> some View {
        OwnStickerTile(sticker: sticker, hint: pick == nil ? "Opens this sticker large" : "Adds this sticker to the page") { picked in
            if let pick { pick(picked) } else { viewing = sticker }
        }
        .heldMenu(Text(stickers.title(of: sticker))) { rows(for: sticker) }
    }

    private var photoTile: some View {
        Button { pickingPhotos = true } label: {
            VStack(spacing: Space.x1) {
                if isAdding { ProgressView() } else { Image(systemName: "photo.badge.plus").font(.title3.weight(.medium)) }
                Text(isAdding ? "Adding…" : "From Photos…").font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.ink)
            .padding(Space.x2)
            .frame(maxWidth: .infinity, minHeight: 110)
            .background(Color.paper, in: RoundedRectangle.bar)
            .overlay { RoundedRectangle.bar.strokeBorder(Color.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4])) }
            .contentShape(Rectangle())
            .contentShape(.hoverEffect, RoundedRectangle.bar)
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .keepsTaps()
        .disabled(isAdding)
        .accessibilityLabel(Text("New Sticker from Photos"))
        .accessibilityHint(Text("Makes stickers of pictures and screenshots"))
        .accessibilityIdentifier("sticker.new")
    }

    // MARK: What can be done to one

    @ViewBuilder
    private func rows(for sticker: CustomSticker) -> some View {
        if let pick {
            Button { pick(stickers.placing(sticker)) } label: { Label("Add to Page", systemImage: "plus.square") }
            if sticker.hasInk {
                Button { pick(.ink(sticker)) } label: { Label("Add as Ink", systemImage: "scribble") }
            }
            MenuBreak()
        }
        Button { viewing = sticker } label: { Label("View Large", systemImage: "arrow.up.left.and.arrow.down.right") }
        Button { copy(sticker) } label: { Label("Copy", systemImage: "doc.on.doc") }
        Button { share(sticker) } label: { Label("Share…", systemImage: "square.and.arrow.up") }
        MenuBreak()
        Button {
            newName = stickers.book.entries[sticker.id]?.name ?? ""
            renaming = sticker
        } label: { Label("Rename…", systemImage: "pencil") }
        OwlLunaMenu {
            OwlLunaPicker(selection: Binding { stickers.book.category(of: sticker.id) } set: { stickers.move(sticker, to: $0) }) {
                ForEach(stickers.book.categories) { item in Text(item.name).tag(UUID?.some(item.id)) }
                Text("No Category").tag(UUID?.none)
            }
        } label: {
            Label("Move to Category", systemImage: "folder")
        }
        MenuBreak()
        Button(role: .destructive) { deleting = sticker } label: { Label("Delete Sticker", systemImage: "trash") }
    }

    private func copy(_ sticker: CustomSticker) {
        do {
            UIPasteboard.general.setData(try Data(contentsOf: sticker.url), forPasteboardType: "public.png")
            AccessibilityNotification.Announcement(String(localized: "Copied")).post()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            failure = error.localizedDescription
        }
    }

    /// Shared as a file named after the sticker, so it can be told apart where it goes.
    private func share(_ sticker: CustomSticker) {
        let name = stickers.title(of: sticker).replacingOccurrences(of: "/", with: "-")
        do {
            let url = try ExportFolder.make(.export) { folder in
                let file = folder.appending(path: "\(name).png")
                try FileManager.default.copyItem(at: sticker.url, to: file)
                return file
            }
            sharing = SharedStickerFile(url: url)
        } catch {
            failure = error.localizedDescription
        }
    }

    // MARK: Photos

    /// One photo opens the sheet, where its look, name and category are chosen. Several go straight into the open category, as they are.
    private func take(_ items: [PhotosPickerItem]) async {
        isAdding = true
        defer { isAdding = false; photos = [] }
        do {
            if items.count == 1 {
                let image = try await picture(items[0])
                if let category { stickers.offer(category) }
                draft = StickerDraft(picture: image)
                return
            }
            for item in items {
                let image = try await picture(item)
                let made = try await Task.detached(priority: .userInitiated) { try StickerMaking.make(from: image, look: .whole) }.value
                try await stickers.add(made, name: "", category: category)
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func picture(_ item: PhotosPickerItem) async throws -> UIImage {
        guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw StickerCutout.Failure.unreadable }
        return image
    }
}

struct SharedStickerFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Stickers one after another, as large as they go: for reading a rule again, and for going over a whole category.
struct StickerViewer: View {
    let list: [CustomSticker]
    let pick: ((StickerPick) -> Void)?
    @State private var shown: String
    @Environment(StickerLibrary.self) private var stickers
    @Environment(\.dismiss) private var dismiss

    init(list: [CustomSticker], start: CustomSticker, pick: ((StickerPick) -> Void)? = nil) {
        self.list = list
        self.pick = pick
        _shown = State(initialValue: start.id)
    }

    private var sticker: CustomSticker? { list.first { $0.id == shown } }

    var body: some View {
        LargePager(title: sticker.map { stickers.title(of: $0) } ?? "", list: list, shown: $shown) { sticker in
            LargeSticker(sticker: sticker, isDark: stickers.isLight(sticker))
        } place: {
            if let pick {
                Button("Add to Page") {
                    guard let sticker else { return }
                    dismiss()
                    pick(stickers.placing(sticker))
                }
                .buttonStyle(.owlLuna(.primary, inBar: true))
                .accessibilityIdentifier("sticker.viewer.add")
            }
        }
    }
}

/// Things one after another, each as large as it goes, with steps from one to the next. They can be covered, to be remembered
/// by their names first and looked at with a tap.
struct LargePager<Item: Identifiable, Page: View, Place: View>: View where Item.ID == String {
    let title: String
    let list: [Item]
    @Binding var shown: String
    @ViewBuilder let page: (Item) -> Page
    /// What can be done with the one shown, in the bar.
    @ViewBuilder let place: Place
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("stickerviewer.covers") private var covers = false
    @State private var uncovered: String?

    private var number: Int { (list.firstIndex { $0.id == shown } ?? 0) + 1 }
    private var motion: Animation { Motion.adaptive(Motion.standard, reduceMotion: reduceMotion) }

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.x3) {
                TabView(selection: $shown) {
                    ForEach(list) { item in
                        page(item)
                            .overlay { if covers, uncovered != item.id { cover(item) } }
                            .tag(item.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: Space.x2) {
                    Button { withAnimation(motion) { covers.toggle() } } label: { Label("Quiz Yourself", systemImage: covers ? "eye.slash" : "eye") }
                        .buttonStyle(.owlLuna(covers ? .primary : .secondary, compact: true))
                        .accessibilityAddTraits(covers ? .isSelected : [])
                        .accessibilityIdentifier("sticker.viewer.covers")
                    Spacer(minLength: Space.x2)
                    if list.count > 1 {
                        Button { step(-1) } label: { Label("Previous", systemImage: "chevron.left") }
                            .disabled(number <= 1)
                            .accessibilityIdentifier("sticker.viewer.previous")
                        Text("\(number) of \(list.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Color.textSecondary)
                        Button { step(1) } label: { Label("Next", systemImage: "chevron.right") }
                            .disabled(number >= list.count)
                            .accessibilityIdentifier("sticker.viewer.next")
                    }
                }
                .buttonStyle(.barIcon)
            }
            .padding(Space.x5)
            .background(Color.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.buttonStyle(.owlLuna(.secondary, inBar: true)).accessibilityIdentifier("sticker.viewer.close")
                }
                .boardBackground()
                ToolbarItem(placement: .confirmationAction) { place }.boardBackground()
            }
        }
        .onChange(of: shown) { uncovered = nil }
        .onChange(of: covers) { uncovered = nil }
        .accessibilityIdentifier("sticker.viewer")
    }

    /// Over one that is to be remembered first.
    private func cover(_ item: Item) -> some View {
        Button { withAnimation(motion) { uncovered = item.id } } label: {
            VStack(spacing: Space.x3) {
                Image(systemName: "eye.slash").font(.title.weight(.light)).foregroundStyle(Color.accentColor)
                Text("What does it say? Tap to look.").font(.headline).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper, in: RoundedRectangle.bar)
            .overlay { RoundedRectangle.bar.strokeBorder(Color.hairline) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Space.x1)
        .transition(.opacity)
        .accessibilityIdentifier("sticker.viewer.cover")
    }

    private func step(_ by: Int) {
        let next = number - 1 + by
        guard list.indices.contains(next) else { return }
        withAnimation(motion) { shown = list[next].id }
    }
}

/// A sticker from its own file, at the full size it was made.
private struct LargeSticker: View {
    let sticker: CustomSticker
    let isDark: Bool
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            StickerGround(isDark: isDark)
            if let image = image ?? StickerThumbs.kept(sticker) {
                Image(uiImage: image).resizable().scaledToFit().padding(Space.x5)
            } else {
                ProgressView()
            }
        }
        .padding(.horizontal, Space.x1)
        .task(id: sticker.id) {
            let url = sticker.url
            image = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: url.path(percentEncoded: false))?.preparingForDisplay() }.value
        }
        .accessibilityHidden(true)
    }
}

/// Adding, naming, ordering and deleting the categories.
struct StickerCategoriesSheet: View {
    @Environment(StickerLibrary.self) private var stickers
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var renaming: StickerBook.Category?
    @State private var newName = ""
    @State private var deleting: StickerBook.Category?
    @State private var taken = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x5) {
                    field
                    VStack(spacing: 0) {
                        ForEach(stickers.book.categories) { item in
                            row(item)
                            if item != stickers.book.categories.last { Color.hairline.frame(height: 1) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.x5)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.surface)
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { add(); dismiss() }.buttonStyle(.owlLuna(.primary, inBar: true)).accessibilityIdentifier("sticker.categories.done")
                }
                .boardBackground()
            }
        }
        .notice("Rename Category", isPresented: Binding(isPresent: $renaming)) {
            TextField("Name", text: $newName)
        } actions: {
            Button("Cancel", role: .cancel) {}
            Button("Save") { if let renaming, !stickers.renameCategory(renaming.id, to: newName) { taken = true } }
        }
        .notice("That name can't be used", isPresented: $taken, message: Text("It is empty, or another category has it.")) { Button("OK", role: .cancel) {} }
        .notice("Delete this category?", isPresented: Binding(isPresent: $deleting), message: Text("Its stickers stay, in no category.")) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { if let deleting { stickers.removeCategory(deleting.id) } }
        }
    }

    private var field: some View {
        HStack(spacing: Space.x2) {
            TextField("New category", text: $draft, prompt: Text("New category").foregroundStyle(Color.textSecondary))
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(add)
                .accessibilityIdentifier("sticker.categories.new")
                .padding(.vertical, Space.x2)
                .owlLunaField(focused: focused) { focused = true }
            Button("Add", action: add)
                .buttonStyle(.owlLuna(.primary))
                .disabled(StickerBook.tidied(draft, limit: StickerBook.categoryLimit) == nil)
        }
    }

    private func add() {
        if stickers.addCategory(draft) != nil { draft = "" }
    }

    private func row(_ item: StickerBook.Category) -> some View {
        let all = stickers.book.categories
        return HStack(spacing: Space.x3) {
            Image(systemName: item.symbol).foregroundStyle(Color.accentColor).frame(width: 28).accessibilityHidden(true)
            Text(item.name).foregroundStyle(Color.ink).lineLimit(1)
            Text(stickers.count(in: item.id), format: .number).font(.footnote.monospacedDigit()).foregroundStyle(Color.textSecondary)
            Spacer(minLength: Space.x2)
            OwlLunaMenu(Text(item.name)) {
                Button { newName = item.name; renaming = item } label: { Label("Rename…", systemImage: "pencil") }
                if item != all.first { Button { stickers.moveCategory(item.id, by: -1) } label: { Label("Move Up", systemImage: "arrow.up") } }
                if item != all.last { Button { stickers.moveCategory(item.id, by: 1) } label: { Label("Move Down", systemImage: "arrow.down") } }
                MenuBreak()
                Button(role: .destructive) { deleting = item } label: { Label("Delete Category", systemImage: "trash") }
            } label: {
                Label("Options for \(item.name)", systemImage: "ellipsis")
            }
            .buttonStyle(.barIcon)
        }
        .frame(minHeight: 52)
    }
}

/// Says that a sticker was made, with a way to the drawer. It goes by itself.
struct StickerMadeNote: View {
    let sticker: CustomSticker
    let open: () -> Void
    let dismiss: () -> Void
    @Environment(StickerLibrary.self) private var stickers: StickerLibrary?

    var body: some View {
        HStack(spacing: Space.x3) {
            OwnStickerImage(sticker: sticker)
                .padding(Space.x1)
                .frame(width: 56, height: 42)
                .background { StickerGround(isDark: stickers?.isLight(sticker) ?? false) }
            Text("Added to your stickers").font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
            Button("Show") {
                dismiss()
                open()
            }
            .buttonStyle(.owlLuna(.primary, compact: true))
            .accessibilityIdentifier("sticker.made.show")
        }
        .padding(.leading, Space.x2)
        .padding(.trailing, Space.x3)
        .padding(.vertical, Space.x2)
        .board(in: RoundedRectangle.bar)
        .padding(Space.x4)
        .task(id: sticker.id) {
            do { try await Task.sleep(for: .seconds(4.5)) } catch { return }
            dismiss()
        }
    }
}

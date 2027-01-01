import SwiftUI

/// Makes a sticker of what the lasso caught, or of a picture: how it looks, where it is filed and what it is called.
/// The category used last is chosen already, so most stickers take one tap here.
struct StickerSheet: View {
    let draft: StickerDraft
    private let onMade: (CustomSticker) -> Void

    @Environment(StickerLibrary.self) private var stickers
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var look: StickerMaking.Look
    @State private var previews: [StickerMaking.Look: UIImage] = [:]
    @State private var failures: [StickerMaking.Look: String] = [:]
    @State private var name = ""
    @State private var category: UUID?
    @State private var addingCategory = false
    @State private var newCategory = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var naming: Bool

    init(draft: StickerDraft, onMade: @escaping (CustomSticker) -> Void = { _ in }) {
        self.draft = draft
        self.onMade = onMade
        _look = State(initialValue: draft.looks.first ?? .whole)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x5) {
                    preview
                    looks
                    section("Category") { categories }
                    section("Name") { nameField }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.x5)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.surface)
            .navigationTitle("Add to My Stickers")
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar {
                CancelToolbarItem { dismiss() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .buttonStyle(.owlLuna(.primary, inBar: true))
                        .disabled(isSaving || failures[look] != nil)
                        .accessibilityIdentifier("sticker.add")
                }
                .boardBackground()
            }
        }
        .accessibilityIdentifier("sticker.sheet")
        .task {
            if !stickers.isLoaded { await stickers.load() }
            category = stickers.book.category(stickers.book.lastCategory)?.id
            // The subject of a photo is looked for only when it is asked for: that takes a moment.
            for look in draft.looks where look != .subject { await draw(look) }
        }
        .task(id: look) { await draw(look) }
        .notice("New Category", isPresented: $addingCategory) {
            TextField("Name", text: $newCategory)
        } actions: {
            Button("Cancel", role: .cancel) {}
            Button("Add") { if let id = stickers.addCategory(newCategory) { category = id } }
        }
        .notice("Something went wrong", message: $errorMessage)
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.x1) {
            Text(title).metaStyle(.footnote).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    // MARK: Look

    private var preview: some View {
        ZStack {
            if let image = previews[look] {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(Space.x4)
                    .transition(.opacity)
                    .id(look)
            } else if let failure = failures[look] {
                Text(failure)
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: 0x3A4256))
                    .multilineTextAlignment(.center)
                    .padding(Space.x5)
            } else {
                ProgressView().tint(Color(hex: 0x3A4256))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 210)
        .background { StickerGround() }
        .animation(Motion.adaptive(Motion.quick, reduceMotion: reduceMotion), value: look)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(failures[look].map { Text($0) } ?? Text("Preview of the sticker"))
        .accessibilityValue(Text(look.title))
    }

    private var looks: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.x2) {
                ForEach(draft.looks) { option in lookButton(option) }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func lookButton(_ option: StickerMaking.Look) -> some View {
        let isChosen = option == look
        return Button { look = option } label: {
            VStack(spacing: Space.x1) {
                Group {
                    if let image = previews[option] {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Image(systemName: option == .subject ? "person.and.background.dotted" : "photo").foregroundStyle(Color(hex: 0x3A4256))
                    }
                }
                .padding(Space.x1 + 2)
                .frame(width: 84, height: 56)
                .background { StickerGround() }
                .overlay { if isChosen { RoundedRectangle.bar.strokeBorder(Color.accentColor, lineWidth: 2.5) } }
                Text(option.title)
                    .font(.caption.weight(isChosen ? .semibold : .regular))
                    .foregroundStyle(isChosen ? Color.ink : Color.textSecondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .keepsTaps()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("sticker.look.\(option.rawValue)")
    }

    private func draw(_ look: StickerMaking.Look) async {
        guard previews[look] == nil, failures[look] == nil else { return }
        let draft = draft
        do {
            let image = try await Task.detached(priority: .userInitiated) { try draft.preview(look) }.value
            previews[look] = image
        } catch {
            failures[look] = error.localizedDescription
        }
    }

    // MARK: Category and name

    private var categories: some View {
        FlowLayout(spacing: Space.x1) {
            ForEach(stickers.book.categories) { item in
                TagChipButton(name: item.name, isChosen: category == item.id) { category = category == item.id ? nil : item.id }
                    .accessibilityIdentifier("sticker.category.\(item.name)")
            }
            TagChipButton(name: String(localized: "New Category"), symbol: "plus") {
                newCategory = ""
                addingCategory = true
            }
            .accessibilityIdentifier("sticker.category.new")
        }
    }

    private var nameField: some View {
        TextField("Name", text: $name, prompt: Text("Optional, such as Z rule").foregroundStyle(Color.textSecondary))
            .submitLabel(.done)
            .focused($naming)
            .onSubmit(add)
            .accessibilityLabel(Text("Name"))
            .accessibilityIdentifier("sticker.name")
            .padding(.vertical, Space.x2)
            .owlLunaField(focused: naming) { naming = true }
    }

    private func add() {
        guard !isSaving, failures[look] == nil else { return }
        isSaving = true
        let draft = draft, look = look
        Task {
            defer { isSaving = false }
            do {
                let made = try await Task.detached(priority: .userInitiated) { try draft.made(look) }.value
                let sticker = try await stickers.add(made, name: name, category: category)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AccessibilityNotification.Announcement(String(localized: "Added to your stickers")).post()
                onMade(sticker)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

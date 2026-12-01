import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ScannedPage: Identifiable {
    let id = UUID()
    let image: UIImage
    /// Text built into a PDF page, if any. When present, OCR is skipped for this page.
    var embeddedText: String? = nil
}

/// Scan or pick pages, read the text, generate cards, review them, then save.
struct NewDeckView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(AuthService.self) private var auth

    enum Phase: Equatable {
        case collecting
        case reading
        case generating
        case reviewing
        case failed(String)
    }

    @State private var phase: Phase = .collecting
    @State private var pages: [ScannedPage] = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showScanner = false
    @State private var showPDFImporter = false
    @State private var recognizedText = ""
    /// Pages that are mostly diagrams, sent to the AI as pictures (kept for Regenerate).
    @State private var diagramImages: [UIImage] = []
    @State private var title = ""
    @State private var drafts: [DraftCard] = []
    /// What the AI wrote, kept to count how many cards were edited or removed before saving.
    @State private var originalDrafts: [DraftCard] = []
    @State private var isSaving = false
    @State private var importMessage: String?
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .collecting:
                    collectView
                case .reading:
                    WorkingView(
                        message: theme.isIndexCard ? "Reading your pages…"
                            : (pages.count == 1 ? "Reading 1 page…" : "Reading \(pages.count) pages…"),
                        pages: pages
                    )
                case .generating:
                    WorkingView(message: theme.isIndexCard ? "Writing your cards…" : "Writing flashcards…", pages: pages)
                case .reviewing:
                    reviewView
                case .failed(let message):
                    failedView(message)
                }
            }
            .themedPage()
            .navigationTitle("New Deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        // Generated cards cost an AI call and may have edits, so ask first.
                        if phase == .reviewing && !drafts.isEmpty {
                            confirmDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .confirmationDialog("Discard these cards?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep editing", role: .cancel) {}
                    } message: {
                        Text("The deck hasn't been saved yet.")
                    }
                }
                if phase == .reviewing {
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            // Saving waits for the server, which can take a moment (or hang offline).
                            ProgressView()
                        } else {
                            Button("Save") { Task { await save() } }
                                .disabled(drafts.isEmpty || title.isEmpty)
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScannerView { images in
                pages += images.map { ScannedPage(image: $0) }
                showScanner = false
            } onCancel: {
                showScanner = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await loadPhotos(items) }
        }
        // Opens the Files app picker, limited to PDFs.
        .fileImporter(isPresented: $showPDFImporter, allowedContentTypes: [.pdf]) { result in
            importPDF(result)
        }
    }

    // MARK: - Collecting pages

    private var collectView: some View {
        VStack(spacing: 20) {
            if pages.isEmpty {
                ContentUnavailableView(
                    "Add some pages",
                    systemImage: "doc.viewfinder",
                    description: Text("Scan slides, handouts, or notes. All pages become one deck.")
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(pages) { page in
                            Image(uiImage: page.image)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 180)
                                .pageThumbnail(classicRadius: 10)
                                .accessibilityLabel("Scanned page")
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        pages.removeAll { $0.id == page.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(theme.text(.title3))
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .accessibilityLabel("Remove page")
                                    .padding(6)
                                }
                        }
                    }
                    .padding(.horizontal)
                }
                Text(pages.count == 1 ? "1 page ready" : "\(pages.count) pages ready")
                    .foregroundStyle(theme.textMuted)
            }

            if let importMessage {
                Text(importMessage)
                    .font(theme.text(.footnote))
                    .foregroundStyle(theme.error)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            VStack(spacing: 12) {
                Button {
                    showScanner = true
                } label: {
                    Label("Scan Pages", systemImage: "camera.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .themedPrimaryButton()
                .disabled(!DocumentScannerView.isSupported)

                PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                    Label("Choose Photos or Screenshots", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .themedSecondaryButton()

                Button {
                    showPDFImporter = true
                } label: {
                    Label("Import PDF", systemImage: "doc.richtext")
                        .frame(maxWidth: .infinity)
                }
                .themedSecondaryButton()

                if !pages.isEmpty {
                    Button {
                        Task { await makeCards() }
                    } label: {
                        Label("Make Flashcards", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .themedGoldButton(classicTint: .green)
                }
            }
            .controlSize(.large)
            .padding(.horizontal)

            Spacer()
        }
        .padding(.top)
    }

    // MARK: - Reviewing AI drafts

    private var reviewView: some View {
        Form {
            // Very long material is cut at the generator's limit. Say so, instead of
            // leaving the back half silently out of the deck.
            if let coverage = CardGenerator.coverage(ofCharacters: recognizedText.count) {
                Section {
                    Label("This was a lot of material, so these cards cover about the first \(Int((coverage * 100).rounded()))%. Make a second deck from the remaining pages to cover the rest.",
                          systemImage: "info.circle")
                        .font(theme.text(.footnote))
                        .foregroundStyle(theme.textMuted)
                }
                .themedRow(.plain)
            }
            Section("Deck Title") {
                TextField("Title", text: $title)
                    .themedRow()
            }

            Section(drafts.count == 1 ? "1 Card" : "\(drafts.count) Cards") {
                ForEach($drafts) { $draft in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Question", text: $draft.front, axis: .vertical)
                            .font(theme.display(17, relativeTo: .headline))
                            .foregroundStyle(theme.textPrimary)
                        TextField("Answer", text: $draft.back, axis: .vertical)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.vertical, 4)
                    .themedRow()
                }
                .onDelete { drafts.remove(atOffsets: $0) }
            }

            Section {
                Button {
                    Task { await generate() }
                } label: {
                    Label("Regenerate Cards", systemImage: "arrow.clockwise")
                }
                .themedRow()
                DisclosureGroup("Text the app read") {
                    Text(recognizedText)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                .themedRow()
            }
        }
        .themedListBackground()
    }

    private func failedView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Something went wrong", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again") { Task { await makeCards() } }
                .themedPrimaryButton()
            Button("Back to Pages") { phase = .collecting }
        }
    }

    // MARK: - Actions

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        importMessage = nil
        var failed = 0
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    print("😡 ERROR: Could not turn the selected photo into an image")
                    failed += 1
                    continue
                }
                pages.append(ScannedPage(image: image))
            } catch {
                print("😡 ERROR: \(error.localizedDescription) loading a selected photo")
                failed += 1
            }
        }
        if failed > 0 {
            importMessage = failed == 1
                ? "Couldn't load one of the photos. Try picking it again."
                : "Couldn't load \(failed) of the photos. Try picking them again."
        }
        photoItems = []
    }

    private func importPDF(_ result: Result<URL, Error>) {
        importMessage = nil
        switch result {
        case .success(let url):
            // Files from the Files app need permission to be read, and it must be handed back.
            let canAccess = url.startAccessingSecurityScopedResource()
            defer { if canAccess { url.stopAccessingSecurityScopedResource() } }
            do {
                let imported = try PDFPageRenderer.pages(from: url)
                pages += imported.pages
                if imported.wasTrimmed {
                    importMessage = "Only the first \(PDFPageRenderer.maxPages) pages were added."
                }
            } catch {
                print("😡 ERROR: \(error.localizedDescription) importing PDF \(url.lastPathComponent)")
                importMessage = error.localizedDescription
            }
        case .failure(let error):
            print("😡 ERROR: \(error.localizedDescription) choosing a PDF")
            importMessage = "Couldn't open that file. Please try again."
        }
    }

    private func makeCards() async {
        phase = .reading
        do {
            let texts = try await TextRecognizer.pageTexts(for: pages)
            // Text-heavy pages go as text; mostly-diagram pages go as pictures.
            let plan = PagePlanner.plan(pageTexts: texts)
            recognizedText = plan.textMaterial
            diagramImages = plan.imagePageIndexes.map { pages[$0].image }
            await generate()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Maps a generation error to the fixed word that gets logged.
    private static func failureReason(for error: Error) -> GenerationFailureReason {
        if error is UsageLimiter.LimitReached { return .limitReached }
        switch error as? GenerationError {
        case .notEnoughText: return .notEnoughText
        case .badResponse: return .badResponse
        default: return .network
        }
    }

    private func generate() async {
        phase = .generating
        do {
            let deck = try await CardGenerator.generate(from: recognizedText, images: diagramImages,
                                                        maxCards: CardGenerator.cardLimit(pageCount: pages.count))
            if title.isEmpty { title = deck.title }
            drafts = deck.cards
            originalDrafts = deck.cards
            phase = .reviewing
        } catch {
            AnalyticsService.generationFailed(Self.failureReason(for: error))
            phase = .failed(error.localizedDescription)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.createDeck(title: title, pageCount: pages.count, drafts: drafts)
            let changes = AnalyticsRules.draftChanges(
                original: originalDrafts.map { ($0.id, $0.front, $0.back) },
                current: drafts.map { ($0.id, $0.front, $0.back) })
            AnalyticsService.deckCreated(pageCount: pages.count, cardCount: drafts.count,
                                         cardsEdited: changes.edited, cardsRemoved: changes.removed,
                                         isGuest: auth.isAnonymous)
            dismiss()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}

/// Shown while reading pages and writing flashcards. Showing the user's own
/// pages makes the wait feel shorter than a bare spinner.
struct WorkingView: View {
    let message: String
    let pages: [ScannedPage]
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 24) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(pages) { page in
                        Image(uiImage: page.image)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 120)
                            .pageThumbnail(classicRadius: 8)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal)
            }
            .frame(height: 120)

            ProgressView()
                .controlSize(.large)
            if theme.isIndexCard {
                Text(message)
                    .font(theme.text(.headline))
                    .foregroundStyle(theme.textMuted)
            } else {
                Text(message)
                    .font(theme.display(20, relativeTo: .headline, weight: .italic))
                    .foregroundStyle(theme.textPrimary)
            }
            Text(pages.count > 8 ? "Longer material can take up to a minute." : "This usually takes about 10 seconds.")
                .font(theme.text(.footnote))
                .foregroundStyle(theme.textMuted)
        }
        .frame(maxHeight: .infinity)
    }
}

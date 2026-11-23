import SwiftUI
import PhotosUI

struct ScannedPage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Scan or pick pages, read the text, generate cards, review them, then save.
struct NewDeckView: View {
    @Environment(DeckStore.self) private var store
    @Environment(\.dismiss) private var dismiss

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
    @State private var recognizedText = ""
    @State private var title = ""
    @State private var drafts: [DraftCard] = []
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .collecting:
                    collectView
                case .reading:
                    ProgressView("Reading your pages…")
                case .generating:
                    ProgressView("Writing flashcards…")
                case .reviewing:
                    reviewView
                case .failed(let message):
                    failedView(message)
                }
            }
            .navigationTitle("New Deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if phase == .reviewing {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }
                            .disabled(drafts.isEmpty || title.isEmpty || isSaving)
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
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                // A thin border so white pages stand out from the white background.
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(.secondary.opacity(0.4), lineWidth: 1)
                                }
                                .accessibilityLabel("Scanned page")
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        pages.removeAll { $0.id == page.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title3)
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
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                Button {
                    showScanner = true
                } label: {
                    Label("Scan Pages", systemImage: "camera.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!DocumentScannerView.isSupported)

                PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                    Label("Choose Photos or Screenshots", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                if !pages.isEmpty {
                    Button {
                        Task { await makeCards() }
                    } label: {
                        Label("Make Flashcards", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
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
            Section("Deck Title") {
                TextField("Title", text: $title)
            }

            Section("\(drafts.count) Cards") {
                ForEach($drafts) { $draft in
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Question", text: $draft.front, axis: .vertical)
                            .font(.headline)
                        TextField("Answer", text: $draft.back, axis: .vertical)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { drafts.remove(atOffsets: $0) }
            }

            Section {
                Button {
                    Task { await generate() }
                } label: {
                    Label("Regenerate Cards", systemImage: "arrow.clockwise")
                }
                DisclosureGroup("Text the app read") {
                    Text(recognizedText)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func failedView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Something went wrong", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again") { Task { await makeCards() } }
                .buttonStyle(.borderedProminent)
            Button("Back to Pages") { phase = .collecting }
        }
    }

    // MARK: - Actions

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                pages.append(ScannedPage(image: image))
            }
        }
        photoItems = []
    }

    private func makeCards() async {
        phase = .reading
        do {
            recognizedText = try await TextRecognizer.recognizeText(in: pages.map(\.image))
            await generate()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func generate() async {
        phase = .generating
        do {
            let deck = try await CardGenerator.generate(from: recognizedText)
            if title.isEmpty { title = deck.title }
            drafts = deck.cards
            phase = .reviewing
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.createDeck(title: title, pageCount: pages.count, drafts: drafts)
            dismiss()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}

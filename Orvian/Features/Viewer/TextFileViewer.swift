import SwiftUI

struct TextFileViewer: View {
    let driveId: Int
    let file: DriveFile

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var matchRanges: [NSRange] = []
    @State private var activeMatchIndex = 0
    @State private var useMonospace = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Ouverture du document…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label("Lecture impossible", systemImage: "doc.text.fill")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Réessayer") {
                            Task { await loadDocument() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        Text(highlightedText)
                            .font(useMonospace ? .callout.monospaced() : .body)
                            .foregroundStyle(OrvianTheme.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(OrvianSpacing.md)
                    }
                    .background(OrvianTheme.canvas)
                }
            }
            .navigationTitle(file.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Rechercher dans le texte")
            .safeAreaInset(edge: .bottom) {
                if !matchRanges.isEmpty {
                    searchNavigationBar
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        useMonospace.toggle()
                    } label: {
                        Image(systemName: useMonospace ? "textformat" : "chevron.left.forwardslash.chevron.right")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(useMonospace ? "Police proportionnelle" : "Police à chasse fixe")

                    Button {
                        Task { await FileDownloadService.shared.downloadAndShare(driveId: driveId, file: file) }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Partager")
                }
            }
        }
        .task(id: "\(driveId)-\(file.id)") {
            await loadDocument()
        }
        .task(id: searchText) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !text.isEmpty else {
                matchRanges = []
                activeMatchIndex = 0
                return
            }
            let found = await TextSearch.ranges(query: trimmed, in: text)
            guard !Task.isCancelled else { return }
            matchRanges = found
            activeMatchIndex = 0
        }
    }

    private var highlightedText: AttributedString {
        var attributed = AttributedString(text)
        guard !matchRanges.isEmpty else { return attributed }
        let nsText = text as NSString
        for (idx, nsRange) in matchRanges.enumerated() {
            guard nsRange.location + nsRange.length <= nsText.length,
                  let stringRange = Range(nsRange, in: text),
                  let attrRange = Range(stringRange, in: attributed) else { continue }
            attributed[attrRange].backgroundColor = idx == activeMatchIndex
                ? OrvianTheme.accent.opacity(0.35)
                : Color.yellow.opacity(0.28)
        }
        return attributed
    }

    private var searchNavigationBar: some View {
        HStack(spacing: 12) {
            Text("\(activeMatchIndex + 1) sur \(matchRanges.count)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
            Spacer()
            Button {
                activeMatchIndex = (activeMatchIndex - 1 + matchRanges.count) % matchRanges.count
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Occurrence précédente")

            Button {
                activeMatchIndex = (activeMatchIndex + 1) % matchRanges.count
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Occurrence suivante")
        }
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.vertical, 4)
        .orvianGlass(in: Capsule())
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.bottom, OrvianSpacing.xs)
    }

    private func loadDocument() async {
        isLoading = true
        errorMessage = nil
        do {
            guard let url = await MediaURLCache.shared.url(driveId: driveId, fileId: file.id) else {
                throw APIError.invalidURL
            }
            let data = try await BoundedDataLoader.load(from: url, maximumBytes: 4_000_000)
            text = try TextFileContent.decode(data)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

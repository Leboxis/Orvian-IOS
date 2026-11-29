import SwiftUI

/// Feuille d'attribution des tags sur un fichier ou une sélection de fichiers.
struct TagsEditorSheet: View {
    let driveId: Int
    let files: [DriveFile]
    var onMutation: ((DriveFile, Category, Bool) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var inFlightCategoryIds: Set<Int> = []
    @State private var errorMessage: String?

    private let service = KDriveService()
    private let library = CategoryLibrary.shared

    private var categories: [Category] {
        let sorted = TagOrderStore.sorted(
            library.categoryList(for: driveId),
            order: TagOrderStore.order(for: driveId)
        )
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sorted }
        let folded = DriveFile.foldedSearchTerm(query)
        return sorted.filter { DriveFile.foldedSearchTerm($0.name).contains(folded) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !library.hasLoaded(for: driveId) && categories.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Chargement des tags…")
                        Spacer()
                    }
                } else if categories.isEmpty {
                    ContentUnavailableView(
                        "Aucun tag",
                        systemImage: "tag",
                        description: Text("Créez des tags depuis l'onglet Tags pour organiser vos fichiers.")
                    )
                } else {
                    ForEach(categories) { category in
                        let state = membershipState(for: category.id)
                        let isBusy = inFlightCategoryIds.contains(category.id)
                        Button {
                            toggle(category, currentlyApplied: state == .all)
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(Color(hex: category.color) ?? OrvianTheme.accent)
                                    .frame(width: 12, height: 12)
                                Text(category.name)
                                    .font(.body)
                                    .foregroundStyle(OrvianTheme.inkPrimary)
                                Spacer()
                                if isBusy {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: state.symbolName)
                                        .font(.title3)
                                        .foregroundStyle(state == .none ? OrvianTheme.inkTertiary : OrvianTheme.accent)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isBusy)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "Filtrer les tags")
            .navigationTitle(files.count == 1 ? "Tags du fichier" : "Tags (\(files.count) éléments)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminer") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .task {
                await library.ensureLoaded(for: driveId)
            }
            .alert(
                "Modification impossible",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private enum MembershipState {
        case none, mixed, all

        var symbolName: String {
            switch self {
            case .none: return "circle"
            case .mixed: return "minus.circle.fill"
            case .all: return "checkmark.circle.fill"
            }
        }
    }

    private func membershipState(for categoryId: Int) -> MembershipState {
        let matches = files.filter { file in
            file.categories?.contains(where: { $0.categoryId == categoryId }) == true
        }.count
        if matches == 0 { return .none }
        if matches == files.count { return .all }
        return .mixed
    }

    private func toggle(_ category: Category, currentlyApplied: Bool) {
        let shouldApply = !currentlyApplied
        let targetIds = files.map(\.id)
        let credential = TokenStore.credentialFingerprint()
        inFlightCategoryIds.insert(category.id)
        Task {
            do {
                if shouldApply {
                    try await service.addCategory(
                        driveId: driveId,
                        fileIds: targetIds,
                        categoryId: category.id,
                        credentialFingerprint: credential
                    )
                } else {
                    try await service.removeCategory(
                        driveId: driveId,
                        fileIds: targetIds,
                        categoryId: category.id,
                        credentialFingerprint: credential
                    )
                }
                for file in files {
                    onMutation?(file, category, shouldApply)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            inFlightCategoryIds.remove(category.id)
        }
    }
}

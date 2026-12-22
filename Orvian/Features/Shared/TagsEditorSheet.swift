import SwiftUI

/// Éditeur de tags d'un élément (fiche fichier, lecteur vidéo…).
/// Reprend exactement les cartes de la grille de l'onglet Tag ; seule une
/// coche distingue les tags déjà appliqués au fichier.
struct TagsEditorSheet: View {
    let driveId: Int
    let file: DriveFile
    /// État des coches à la réouverture : sans lui, la feuille repartirait
    /// des catégories figées du modèle `file`, périmées après une première
    /// édition dans la même session. L'appelant qui suit les changements
    /// (lecteur vidéo…) le renseigne ; sinon repli sur le fichier.
    var initialAppliedIds: Set<Int>?
    let onChanged: ((Category, Bool) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var categories: [Category] = []
    @State private var appliedCategoryIds: Set<Int>
    @State private var pendingCategoryIds: Set<Int> = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadError: String?

    @State private var mutationCredentialFingerprint = TokenStore.credentialFingerprint()
    private let service = KDriveService()
    /// Colonnes pilotées par Réglages → Affichage → Colonnes des tags.
    @AppStorage("tagGridColumns") private var tagGridColumns = 2
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        driveId: Int,
        file: DriveFile,
        initialAppliedIds: Set<Int>? = nil,
        onChanged: ((Category, Bool) -> Void)?
    ) {
        self.driveId = driveId
        self.file = file
        self.initialAppliedIds = initialAppliedIds
        self.onChanged = onChanged
        _appliedCategoryIds = State(initialValue: initialAppliedIds ?? Set((file.categories ?? []).map(\.categoryId)))
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Chargement des tags…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let loadError {
                    ContentUnavailableView {
                        Label("Tags indisponibles", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(loadError)
                    } actions: {
                        Button("Réessayer") { Task { await load() } }
                    }
                } else if categories.isEmpty {
                    ContentUnavailableView {
                        Label("Aucun tag", systemImage: "tag")
                    } description: {
                        Text("Créez des tags dans l'onglet Tags pour les appliquer ici.")
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: editorColumns, spacing: DS.gridSpacing) {
                            ForEach(categories) { category in
                                tagCell(category)
                            }
                        }
                        .padding(.horizontal, DS.gridMargin)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(DS.Status.errorInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 12)
                        }

                    }
                }
            }
            .navigationTitle("Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.callout.weight(.medium))
                    }
                    .accessibilityLabel("Fermer")
                    .disabled(!pendingCategoryIds.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(!pendingCategoryIds.isEmpty)
        .task { await load() }
    }

    /// Grille resserrée : cartes compactes et colonnes du réglage partagé.
    private var editorColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: DS.gridSpacing), count: dynamicTypeSize.isAccessibilitySize ? 1 : min(3, max(2, tagGridColumns)))
    }

    /// Même carte que la grille dédiée, enrichie d'une coche de sélection.
    private func tagCell(_ category: Category) -> some View {
        let isApplied = appliedCategoryIds.contains(category.id)
        return Button {
            Task { await toggle(category) }
        } label: {
            TagGridCard(category: category, compact: true)
                .overlay(alignment: .topTrailing) {
                    if isApplied {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(Color.accentColor, in: Circle())
                            .padding(5)
                            .accessibilityHidden(true)
                    }
                }
                .overlay {
                    if isApplied {
                        RoundedRectangle(cornerRadius: DS.compactRadius, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(pendingCategoryIds.contains(category.id))
        .accessibilityValue(isApplied ? "Appliqué" : "Non appliqué")
        .accessibilityAddTraits(isApplied ? .isSelected : [])
        .accessibilityHint("Touchez pour appliquer ou retirer ce tag")
    }

    private func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            try await CategoryLibrary.shared.requireLoaded(for: driveId)
            // Les listes (`with=is_favorite,categories`) fournissent les coches ;
            // la fiche individuelle n'est consultée que si elles manquent
            // (recherche par tag…). L'appelant qui suit déjà les changements
            // garde la main sur les coches.
            if initialAppliedIds == nil {
                if let ids = file.categories {
                    appliedCategoryIds = Set(ids.map(\.categoryId))
                } else {
                    let info = try await service.fileInfo(driveId: driveId, fileId: file.id)
                    appliedCategoryIds = Set((info.categories ?? []).map(\.categoryId))
                }
            }
            categories = TagOrderStore.sorted(CategoryLibrary.shared.categoryList(for: driveId), order: TagOrderStore.order(for: driveId))
        } catch {
            loadError = "Impossible de charger les tags : \(error.localizedDescription)"
        }
    }

    @MainActor
    private func toggle(_ category: Category) async {
        guard mutationCredentialFingerprint == TokenStore.credentialFingerprint(), !Task.isCancelled,
              pendingCategoryIds.insert(category.id).inserted else { return }
        defer { pendingCategoryIds.remove(category.id) }
        let isApplying = !appliedCategoryIds.contains(category.id)
        if isApplying {
            appliedCategoryIds.insert(category.id)
        } else {
            appliedCategoryIds.remove(category.id)
        }
        errorMessage = nil
        do {
            if isApplying {
                try await service.addCategory(driveId: driveId, fileId: file.id, categoryId: category.id, credentialFingerprint: mutationCredentialFingerprint)
            } else {
                try await service.removeCategory(driveId: driveId, fileId: file.id, categoryId: category.id, credentialFingerprint: mutationCredentialFingerprint)
            }
            guard mutationCredentialFingerprint == TokenStore.credentialFingerprint(), !Task.isCancelled else { return }
            onChanged?(category, isApplying)
        } catch {
            if isApplying {
                appliedCategoryIds.remove(category.id)
            } else {
                appliedCategoryIds.insert(category.id)
            }
            errorMessage = "Impossible de modifier le tag : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
        }
    }
}

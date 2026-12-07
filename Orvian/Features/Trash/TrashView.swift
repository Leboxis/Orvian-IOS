import SwiftUI

/// Corbeille du drive : consultation (miniatures, sous-dossiers et restauration),
/// sélection (un par un ou tout d'un coup), vidage complet et suppression définitive.
struct TrashView: View {
    let driveId: Int
    let router: ViewerRouter
    var directory: DriveFile? = nil

    @State private var viewModel: FileGridViewModel
    @State private var selectionMode = false
    @State private var selectedIDs: Set<Int> = []
    @State private var showDeleteConfirm = false
    @State private var showEmptyTrashConfirm = false
    @State private var isEmptyingTrash = false
    @State private var emptyTrashError: String?
    @State private var trashCount: Int?
    @State private var openedFolder: DriveFile?
    /// Fichier tapé hors mode sélection : ouvrir (dossier), restauration ou suppression définitive.
    @State private var tappedFile: DriveFile?
    @State private var showFileActions = false
    /// Suppression définitive d'un seul fichier, après confirmation explicite.
    /// Elle était auparavant déclenchée directement par le bouton du menu.
    @State private var pendingPermanentDelete: DriveFile?

    init(driveId: Int, router: ViewerRouter, directory: DriveFile? = nil) {
        self.driveId = driveId
        self.router = router
        self.directory = directory
        let source: FileSource = directory.map { .trashDirectory($0.id) } ?? .trash
        _viewModel = State(initialValue: FileGridViewModel(source: source, driveId: driveId))
    }

    private var navigationTitleText: String {
        if let directory { return directory.name }
        if let trashCount, trashCount > 0 { return "Corbeille (\(trashCount))" }
        return "Corbeille"
    }

    var body: some View {
        FileGridView(
            viewModel: viewModel,
            grouping: nil,
            onOpenDirectory: { tap($0) },
            onOpenFile: { file, _ in tap(file) },
            searchText: "",
            filters: .init(),
            allowsPullToRefresh: true,
            selectionMode: selectionMode,
            selectedIDs: selectedIDs,
            onToggleSelection: { file in toggle(file) }
        )
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedFolder) { folder in
            TrashView(driveId: driveId, router: router, directory: folder)
        }
        .task(id: driveId) {
            guard directory == nil else { return }
            await loadTrashCount()
        }
        .onChange(of: viewModel.itemsRevision) { _, _ in
            guard directory == nil else { return }
            if viewModel.items.isEmpty && !viewModel.hasMore {
                trashCount = 0
            } else {
                Task { await loadTrashCount() }
            }
        }
        .toolbar {
            if selectionMode {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        endSelection()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.callout.weight(.medium))
                    }
                    .accessibilityLabel("Annuler la sélection")
                }

                ToolbarItem(placement: .principal) {
                    Text(selectionTitle)
                        .font(.headline)
                        .lineLimit(1)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        toggleAll()
                    } label: {
                        Image(systemName: allSelected ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .accessibilityLabel(allSelected ? "Tout désélectionner" : "Tout sélectionner")

                    Button {
                        Task { await restoreSelected() }
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(selectedIDs.isEmpty)
                    .accessibilityLabel("Restaurer")

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(selectedIDs.isEmpty)
                    .accessibilityLabel("Supprimer définitivement")
                }
            } else {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if directory == nil {
                        Button(role: .destructive) {
                            showEmptyTrashConfirm = true
                        } label: {
                            Image(systemName: "trash.slash")
                        }
                        .disabled(viewModel.items.isEmpty || isEmptyingTrash)
                        .accessibilityLabel("Vider la corbeille")
                    }

                    Button {
                        selectionMode = true
                    } label: {
                        Image(systemName: "checkmark.circle")
                    }
                    .disabled(viewModel.items.isEmpty || isEmptyingTrash)
                    .accessibilityLabel("Sélectionner")
                }
            }
        }
        .confirmationDialog("Supprimer définitivement ?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Supprimer \(selectedIDs.count) élément\(selectedIDs.count > 1 ? "s" : "")", role: .destructive) {
                Task { await deleteSelected() }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Cette action est irréversible : les fichiers sélectionnés seront définitivement effacés du drive.")
        }
        .confirmationDialog(
            "« \(tappedFile?.name ?? "") » est dans la corbeille",
            isPresented: $showFileActions,
            titleVisibility: .visible
        ) {
            if let file = tappedFile {
                if file.isDirectory {
                    Button("Ouvrir le dossier") {
                        openedFolder = file
                    }
                }
                Button(file.isImage || file.isVideo ? "Restaurer et ouvrir" : "Restaurer") {
                    Task { await restoreAndOpen(file) }
                }
                Button("Supprimer définitivement", role: .destructive) {
                    pendingPermanentDelete = file
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("La restauration remet le fichier à son emplacement d'origine (ou à la racine du drive).")
        }
        .background {
            Color.clear
                .confirmationDialog(
                    "Vider la corbeille ?",
                    isPresented: $showEmptyTrashConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Vider définitivement", role: .destructive) {
                        Task { await emptyTrash() }
                    }
                    Button("Annuler", role: .cancel) {}
                } message: {
                    Text("Tous les éléments de la corbeille seront définitivement effacés du drive. Cette action est irréversible.")
                }
        }
        .alert(
            "Impossible de vider la corbeille",
            isPresented: Binding(get: { emptyTrashError != nil }, set: { if !$0 { emptyTrashError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(emptyTrashError ?? "")
        }
        // Confirmation de la suppression définitive d'un seul fichier. Posée
        // sur un nœud distinct : deux boîtes de dialogue de même nature
        // chaînées sur la même vue ne s'affichent pas toutes les deux.
        .background {
            Color.clear
                .confirmationDialog(
                    "Supprimer définitivement ?",
                    isPresented: Binding(
                        get: { pendingPermanentDelete != nil },
                        set: { if !$0 { pendingPermanentDelete = nil } }
                    ),
                    titleVisibility: .visible,
                    presenting: pendingPermanentDelete
                ) { file in
                    Button("Supprimer définitivement", role: .destructive) {
                        Task { await viewModel.permanentlyDelete(file) }
                    }
                    Button("Annuler", role: .cancel) {}
                } message: { file in
                    Text("« \(file.name) » sera définitivement effacé du drive. Cette action est irréversible.")
                }
        }
    }

    private func loadTrashCount() async {
        if let count = try? await KDriveService().trashCount(driveId: driveId) {
            trashCount = count
        }
    }

    private func emptyTrash() async {
        guard !isEmptyingTrash else { return }
        isEmptyingTrash = true
        defer { isEmptyingTrash = false }
        do {
            try await KDriveService().emptyTrash(driveId: driveId)
            trashCount = 0
            selectedIDs.removeAll()
            selectionMode = false
            await viewModel.reload(forceNetwork: true, refreshCount: false)
        } catch {
            emptyTrashError = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Tous les éléments actuellement chargés sont-ils sélectionnés ?
    private var allSelected: Bool {
        !viewModel.items.isEmpty && selectedIDs.isSuperset(of: Set(viewModel.items.map(\.id)))
    }

    private var selectionTitle: String {
        guard !selectedIDs.isEmpty else { return "Sélection" }
        return "\(selectedIDs.count) sélectionné\(selectedIDs.count > 1 ? "s" : "")"
    }

    private func endSelection() {
        selectionMode = false
        selectedIDs.removeAll()
    }

    private func toggle(_ file: DriveFile) {
        if selectedIDs.contains(file.id) {
            selectedIDs.remove(file.id)
        } else {
            selectedIDs.insert(file.id)
        }
    }

    private func toggleAll() {
        if allSelected {
            selectedIDs = []
        } else {
            selectedIDs = Set(viewModel.items.map(\.id))
        }
    }

    private func tap(_ file: DriveFile) {
        tappedFile = file
        showFileActions = true
    }

    /// Restaure le fichier puis l'ouvre dans la visionneuse si c'est une
    /// image ou une vidéo (seul moyen de les consulter depuis la corbeille).
    private func restoreAndOpen(_ file: DriveFile) async {
        let restored = await viewModel.restore(file)
        if restored, file.isImage || file.isVideo {
            router.open(file, siblings: [file])
        }
    }

    private func restoreSelected() async {
        let ids = selectedIDs
        guard !ids.isEmpty else { return }
        let restored = await viewModel.restore(ids: ids)
        selectedIDs.subtract(restored)
        if selectedIDs.isEmpty {
            selectionMode = false
        }
    }

    private func deleteSelected() async {
        let ids = selectedIDs
        guard !ids.isEmpty else { return }
        let deleted = await viewModel.permanentlyDelete(ids: ids)
        // Ne retire de la sélection que les suppressions réussies : en cas
        // d'échec total ou partiel, l'utilisateur garde le reste sélectionné
        // pour retenter sans tout recommencer (l'erreur est affichée par
        // l'alerte de FileGridView).
        selectedIDs.subtract(deleted)
        if selectedIDs.isEmpty {
            selectionMode = false
        }
    }
}
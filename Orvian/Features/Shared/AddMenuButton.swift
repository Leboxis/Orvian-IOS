import PhotosUI
import SwiftUI

/// Menu d'ajout dans un dossier (Nouveau dossier, Photothèque, Fichiers).
struct AddMenuButton: View {
    let driveId: Int
    let directoryId: Int
    var onCreatedFolder: () -> Void
    var onUploaded: ([DriveFile]) -> Void

    @State private var showNewFolderAlert = false
    @State private var folderName = ""
    @State private var isCreatingFolder = false
    @State private var createError: String?

    @State private var showPhotosPicker = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var showDocumentPicker = false

    @Environment(\.canImportFiles) private var canImportFiles

    private let service = KDriveService()

    var body: some View {
        Menu {
            Button {
                folderName = ""
                showNewFolderAlert = true
            } label: {
                Label("Nouveau dossier", systemImage: "folder.badge.plus")
            }

            Divider()

            Button {
                showPhotosPicker = true
            } label: {
                Label("Importer photos et vidéos", systemImage: "photo.on.rectangle.angled")
            }

            Button {
                showDocumentPicker = true
            } label: {
                Label("Importer des fichiers", systemImage: "doc.badge.plus")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!canImportFiles(driveId) || isCreatingFolder)
        .hoverEffect(.highlight)
        .accessibilityLabel("Ajouter dans ce dossier")
        .alert("Nouveau dossier", isPresented: $showNewFolderAlert) {
            TextField("Nom du dossier", text: $folderName)
                .autocorrectionDisabled()
            Button("Annuler", role: .cancel) {}
            Button("Créer") {
                createFolder()
            }
            .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Saisissez le nom du nouveau dossier.")
        }
        .alert(
            "Création impossible",
            isPresented: Binding(
                get: { createError != nil },
                set: { if !$0 { createError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { createError = nil }
        } message: {
            Text(createError ?? "")
        }
        .photosPicker(
            isPresented: $showPhotosPicker,
            selection: $selectedPhotos,
            maxSelectionCount: 25,
            matching: .any(of: [.images, .videos])
        )
        .onChange(of: selectedPhotos) { _, items in
            guard !items.isEmpty else { return }
            selectedPhotos = []
            UploadManager.shared.enqueuePhotos(
                driveId: driveId,
                directoryId: directoryId,
                items: items,
                onDone: onUploaded
            )
        }
        .sheet(isPresented: $showDocumentPicker) {
            DocumentPicker { urls in
                showDocumentPicker = false
                guard !urls.isEmpty else { return }
                UploadManager.shared.enqueueDocuments(
                    driveId: driveId,
                    directoryId: directoryId,
                    urls: urls,
                    onDone: onUploaded
                )
            }
        }
    }

    private func createFolder() {
        let trimmed = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isCreatingFolder else { return }
        let credential = TokenStore.credentialFingerprint()
        isCreatingFolder = true
        Task {
            do {
                try await service.createFolder(
                    driveId: driveId,
                    directoryId: directoryId,
                    name: trimmed,
                    credentialFingerprint: credential
                )
                onCreatedFolder()
            } catch {
                createError = error.localizedDescription
            }
            isCreatingFolder = false
        }
    }
}

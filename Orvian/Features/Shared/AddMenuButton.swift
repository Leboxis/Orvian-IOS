import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CoreTransferable

/// Représentation fichier sur disque pour l'import Transferable PhotosUI
private struct PickedPhotoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .item) { picked in
            SentTransferredFile(picked.url)
        } importing: { received in
            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("Uploads", isDirectory: true)
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let tempURL = tempDir.appendingPathComponent(UUID().uuidString + "_" + received.file.lastPathComponent)
            try? FileManager.default.removeItem(at: tempURL)
            try FileManager.default.copyItem(at: received.file, to: tempURL)
            return PickedPhotoFile(url: tempURL)
        }
    }
}

/// Bouton « + » d'un dossier : créer un dossier, importer des fichiers
/// ou importer des photos/vidéos (upload kDrive).
struct AddMenuButton: View {
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.interfaceStyle) private var interfaceStyle
    @Environment(\.obsidienneDock) private var obsidienneDock
    @Environment(\.isActiveTab) private var isActiveTab
    let directoryId: Int
    let driveId: Int
    @Binding var isBusy: Bool
    @Binding var busyMessage: String
    @Binding var errorMessage: String?
    let onFolderCreated: () -> Void
    let onDone: ([DriveFile]) -> Void

    @State private var showFolderAlert = false
    @State private var folderName = ""
    @State private var showDocumentPicker = false
    @State private var showPhotosPicker = false
    @State private var photoItems: [PhotosPickerItem] = []

    private let service = KDriveService()

    var body: some View {
        Menu {
            Button {
                folderName = ""
                showFolderAlert = true
            } label: {
                Label("Nouveau dossier", systemImage: "folder.badge.plus")
            }
            Button {
                showPhotosPicker = true
            } label: {
                Label("Importer photos / vidéos", systemImage: "photo.on.rectangle.angled")
            }
            Button {
                showDocumentPicker = true
            } label: {
                Label("Importer des fichiers", systemImage: "doc.badge.plus")
            }
        } label: {
            let isCloudFAB = interfaceStyle.isCloud && !iPadLayout.isPad
            Image(systemName: "plus")
                .font(isCloudFAB ? .title3.weight(.semibold) : .headline.weight(.semibold))
                .foregroundStyle(isCloudFAB ? Color.white : CloudPalette.accentColor(for: interfaceStyle))
                .frame(width: iPadLayout.isPad ? 44 : (isCloudFAB ? 54 : 52),
                       height: iPadLayout.isPad ? 44 : (isCloudFAB ? 54 : 52))
                .contentShape(Circle())
        }
        .disabled(isBusy)
        .alert("Nouveau dossier", isPresented: $showFolderAlert) {
            TextField("Nom du dossier", text: $folderName)
            Button("Créer") {
                let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
                // Un nom vide doit produire un message : sans cela l'alerte
                // se ferme et rien ne se passe, sans explication.
                guard !name.isEmpty else {
                    errorMessage = "Le nom du dossier ne peut pas être vide."
                    return
                }
                Task { await createFolder(named: name) }
            }
            Button("Annuler", role: .cancel) {}
        }
        .sheet(isPresented: $showDocumentPicker) {
            DocumentPicker { urls in
                guard !urls.isEmpty else { return }
                UploadManager.shared.enqueueDocuments(driveId: driveId, directoryId: directoryId, urls: urls) { uploadedFiles in
                    onDone(uploadedFiles)
                }
            }
        }
        .photosPicker(
            isPresented: $showPhotosPicker,
            selection: $photoItems,
            maxSelectionCount: 20,
            matching: .any(of: [.images, .videos]),
            preferredItemEncoding: .current
        )
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            let picked = items
            photoItems = []
            UploadManager.shared.enqueuePhotos(driveId: driveId, directoryId: directoryId, items: picked) { uploadedFiles in
                onDone(uploadedFiles)
            }
        }
        .onChange(of: obsidienneDock?.pendingAddAction) { _, action in
            guard isActiveTab, let action else { return }
            obsidienneDock?.pendingAddAction = nil
            switch action {
            case .newFolder:
                folderName = ""
                showFolderAlert = true
            case .importPhotos:
                showPhotosPicker = true
            case .importFiles:
                showDocumentPicker = true
            }
        }
    }

    // MARK: - Actions

    private func createFolder(named name: String) async {
        isBusy = true
        busyMessage = "Création du dossier…"
        defer { isBusy = false }
        do {
            try await service.createFolder(driveId: driveId, directoryId: directoryId, name: name)
            onFolderCreated()
        } catch {
            errorMessage = "Dossier non créé : \(message(for: error))"
        }
    }

    // MARK: - Helpers

    private func message(for error: Error) -> String {
        (error as? APIError)?.errorDescription ?? error.localizedDescription
    }
}

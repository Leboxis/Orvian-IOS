import SwiftUI

/// Alias sémantique pour l'attribution de tags depuis l'onglet Accueil.
struct ApplyTagsSheet: View {
    let driveId: Int
    let files: [DriveFile]
    var onMutation: ((DriveFile, Category, Bool) -> Void)? = nil

    var body: some View {
        TagsEditorSheet(driveId: driveId, files: files, onMutation: onMutation)
    }
}

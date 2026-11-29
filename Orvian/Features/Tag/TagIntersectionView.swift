import SwiftUI

struct TagIntersectionView: View {
    let drive: Drive
    let intersection: TagIntersection
    let router: ViewerRouter
    var onOpenDirectory: (DriveFile) -> Void

    private var title: String {
        let library = CategoryLibrary.shared.categories(for: drive.id)
        let names = intersection.ids.compactMap { library[$0]?.name }
        if names.isEmpty { return "Croisement de tags" }
        return names.joined(separator: " + ")
    }

    var body: some View {
        ScopedFileBrowserView(
            title: title,
            source: .intersection(intersection),
            drive: drive,
            router: router,
            scope: .tag,
            emptyTitle: "Aucun fichier commun",
            emptySymbol: "tag.slash",
            emptyDescription: "Aucun élément ne possède tous les tags sélectionnés simultanément.",
            onOpenDirectory: onOpenDirectory
        )
    }
}

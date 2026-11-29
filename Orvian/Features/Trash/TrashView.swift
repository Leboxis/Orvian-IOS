import SwiftUI

struct TrashView: View {
    let drive: Drive
    let router: ViewerRouter

    @AppStorage("homeFilePresentation") private var presentation = FilePresentation.grid
    @State private var viewModel: FileGridViewModel
    @State private var filters = FileFilters()
    @State private var selectionMode = false

    init(drive: Drive, router: ViewerRouter) {
        self.drive = drive
        self.router = router
        self._viewModel = State(initialValue: FileGridViewModel(source: .trash, driveId: drive.id))
    }

    var body: some View {
        let snapshot = viewModel.visibleSnapshot(filters: filters, searchText: "", foldersFirst: true)

        FileGridView(
            viewModel: viewModel,
            snapshot: snapshot,
            presentation: presentation,
            selectionMode: selectionMode,
            onSelectionModeChange: { selectionMode = $0 },
            onOpenDirectory: { _ in },
            onOpenFile: { _, _ in },
            emptyTitle: "Corbeille vide",
            emptySymbol: "trash",
            emptyDescription: "Les éléments supprimés restent récupérables ici avant leur suppression définitive."
        )
        .background(OrvianTheme.canvas)
        .navigationTitle("Corbeille")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                FilterMenu(
                    filters: $filters,
                    allowsDirectoryToggle: true,
                    supportsDurationAndOrientation: false
                )
                FilePresentationToggle(presentation: $presentation)
                Button {
                    selectionMode.toggle()
                } label: {
                    if selectionMode {
                        Text("Terminer")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(OrvianTheme.accent)
                    } else {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                }
                .disabled(snapshot.items.isEmpty && !selectionMode)
                .accessibilityLabel(selectionMode ? "Terminer la sélection" : "Sélectionner")
            }
        }
        .task(id: drive.id) {
            await viewModel.loadIfNeeded()
        }
    }
}

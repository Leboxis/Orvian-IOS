import SwiftUI

/// Vue paginée (12 éléments par page, pagination infinie au défilement)
/// pour les uploads récents et les favoris dans l'onglet Profil.
struct RecentFilesView: View {
    let driveId: Int
    let title: String
    let source: FileSource
    let router: ViewerRouter

    @State private var viewModel: FileGridViewModel
    @State private var filters: FileFilters
    private let path: Binding<NavigationPath>?

    init(
        driveId: Int,
        title: String,
        source: FileSource,
        router: ViewerRouter,
        path: Binding<NavigationPath>? = nil
    ) {
        self.driveId = driveId
        self.title = title
        self.path = path
        // Le petit flux récent et l’aperçu Profil partagent exactement la
        // même clé et la même taille de page ; les favoris restent inchangés.
        let sharedSource: FileSource
        if case .recents = source {
            sharedSource = RecentUploadsLoader.source
        } else {
            sharedSource = source
        }
        self.source = sharedSource
        self.router = router
        let model = FileGridViewModel(source: sharedSource, driveId: driveId)
        let restored = FileFiltersStore.load(scope: .home)
        model.applySort(restored)
        _filters = State(initialValue: restored)
        _viewModel = State(initialValue: model)
    }

    var body: some View {
        FileGridView(
            viewModel: viewModel,
            onOpenDirectory: path == nil ? nil : { folder in
                Motion.withoutNavigationAnimation {
                    path?.wrappedValue.append(folder)
                }
            },
            onOpenFile: { file, siblings in
                router.open(
                    file,
                    siblings: siblings,
                    filters: filters,
                    searchText: "",
                    viewModel: viewModel
                )
            },
            filters: filters
        )
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: filters) { _, newFilters in
            FileFiltersStore.save(newFilters, scope: .home)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                FilterMenu(filters: $filters)
            }
        }
        .navigationDestination(for: DriveFile.self) { directory in
            DirectoryView(
                directory: directory,
                driveId: driveId,
                crumbs: [title, directory.name],
                router: router,
                onOpenFolder: { folder in
                    Motion.withoutNavigationAnimation {
                        path?.wrappedValue.append(folder)
                    }
                }
            )
        }
    }
}

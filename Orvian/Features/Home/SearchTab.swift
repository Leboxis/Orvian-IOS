import SwiftUI

/// Onglet de recherche iOS 26 (mode App Fichiers B) alimenté par `Tab(role: .search)`.
struct SearchTab: View {
    let driveId: Int
    let router: ViewerRouter
    @Binding var path: [DriveFile]
    let isSelected: Bool

    @State private var query = ""
    @State private var filters = FileFilters()
    @State private var activeQuery = ""
    @State private var viewModel: FileGridViewModel?
    @State private var resultsReady = false

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if trimmedQuery.isEmpty {
                    ContentUnavailableView {
                        Label("Rechercher", systemImage: "magnifyingglass")
                    } description: {
                        Text("Cherchez un fichier ou un dossier dans tout votre drive.")
                    }
                } else if let viewModel {
                    FileGridView(
                        viewModel: viewModel,
                        onOpenDirectory: { folder in
                            Motion.withoutNavigationAnimation { path.append(folder) }
                        },
                        onOpenFile: { file, siblings in
                            router.open(file, siblings: siblings, filters: filters, searchText: activeQuery, viewModel: viewModel)
                        },
                        searchText: activeQuery,
                        filters: filters,
                        allowsPullToRefresh: true
                    )
                } else {
                    ProgressView("Recherche…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Recherche")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, prompt: "Fichiers et dossiers…")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    FilterMenu(filters: $filters)
                }
            }
            .navigationDestination(for: DriveFile.self) { directory in
                let index = path.firstIndex(where: { $0.id == directory.id })
                let crumbs = index.map { Array(path[...$0].map(\.name)) } ?? [directory.name]
                DirectoryView(
                    directory: directory,
                    driveId: driveId,
                    crumbs: crumbs,
                    router: router,
                    isActive: isSelected,
                    showsSearchBar: true,
                    onNavigateAncestor: { depth in
                        Motion.withoutNavigationAnimation { path = Array(path.prefix(depth)) }
                    },
                    onOpenFolder: { folder in
                        Motion.withoutNavigationAnimation { path.append(folder) }
                    }
                )
            }
        }
        .task(id: trimmedQuery) {
            guard !trimmedQuery.isEmpty else {
                viewModel = nil
                activeQuery = ""
                resultsReady = false
                return
            }
            if activeQuery == trimmedQuery, resultsReady, viewModel != nil { return }
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            let model = FileGridViewModel(source: .search(query: trimmedQuery, directoryId: nil), driveId: driveId)
            model.applySort(filters)
            activeQuery = trimmedQuery
            viewModel = model
            resultsReady = false
            await model.reload()
            resultsReady = !Task.isCancelled
        }
        .onChange(of: filters) { _, updated in
            viewModel?.applySort(updated)
            Task { await viewModel?.syncSort(with: updated) }
        }
    }
}

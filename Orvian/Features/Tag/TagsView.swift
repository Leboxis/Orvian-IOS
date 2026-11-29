import SwiftUI

private enum TagRoute: Hashable {
    case category(Category)
    case intersection(TagIntersection)
    case folder(DriveFile)
}

struct TagsView: View {
    let drive: Drive
    let router: ViewerRouter
    @Bindable var navState: TabNavigationState

    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight

    @AppStorage("tagsLayout") private var phoneTagsLayout = FilePresentation.grid
    @AppStorage("padTagsLayout") private var padTagsLayout = FilePresentation.list
    @AppStorage("tagGridColumns") private var tagGridColumns = 2

    @State private var searchText = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isReordering = false
    @State private var orderedIDs: [Int] = []
    @State private var editorTarget: Category?
    @State private var showCreateSheet = false
    @State private var deleteTarget: Category?

    private let service = KDriveService()
    private let library = CategoryLibrary.shared

    private var padNavigation: IPadTagNavigation {
        get { navState.iPadTags }
        nonmutating set { navState.iPadTags = newValue }
    }

    private var usesSplitLayout: Bool {
        iPadLayout.isPad && horizontalSizeClass == .regular
    }

    private var layoutBinding: Binding<FilePresentation> {
        iPadLayout.isPad ? $padTagsLayout : $phoneTagsLayout
    }

    private var categories: [Category] {
        let base = library.categoryList(for: drive.id)
        let savedOrder = TagOrderStore.order(for: drive.id)
        let sorted = TagOrderStore.sorted(base, order: orderedIDs.isEmpty ? savedOrder : orderedIDs)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sorted }
        let folded = DriveFile.foldedSearchTerm(query)
        return sorted.filter { DriveFile.foldedSearchTerm($0.name).contains(folded) }
    }

    var body: some View {
        Group {
            if usesSplitLayout {
                iPadSplitBody
            } else {
                iPhoneStackBody
            }
        }
        .environment(\.fileBrowserScope, .tag)
        .task(id: drive.id) {
            await loadTags(force: false)
        }
        .sheet(isPresented: $showCreateSheet) {
            TagEditModal(driveId: drive.id, existing: nil) {
                Task { await loadTags(force: true) }
            }
        }
        .sheet(item: $editorTarget) { category in
            TagEditModal(driveId: drive.id, existing: category) {
                Task { await loadTags(force: true) }
            }
        }
        .alert(
            "Supprimer le tag ?",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            )
        ) {
            Button("Annuler", role: .cancel) { deleteTarget = nil }
            Button("Supprimer", role: .destructive) {
                if let target = deleteTarget {
                    deleteTarget = nil
                    deleteCategory(target)
                }
            }
        } message: {
            if let target = deleteTarget {
                Text("Le tag « \(target.name) » sera retiré de tous les fichiers.")
            }
        }
    }

    // MARK: - iPad Split View

    private var iPadSplitBody: some View {
        NavigationSplitView(columnVisibility: $navState.splitVisibility) {
            catalogueContent(isSidebar: true)
                .navigationTitle("Tags")
                .toolbar { catalogueToolbar }
        } detail: {
            NavigationStack(path: $navState.tagsPath) {
                iPadDetailRoot
                    .navigationDestination(for: TagRoute.self) { route in
                        routeDestination(route)
                    }
            }
        }
    }

    @ViewBuilder
    private var iPadDetailRoot: some View {
        if navState.tagIntersection.selectedIDs.count >= 2 {
            TagIntersectionView(
                drive: drive,
                intersection: TagIntersection(navState.tagIntersection.selectedIDs),
                router: router,
                onOpenDirectory: { folder in
                    navState.tagsPath.append(TagRoute.folder(folder))
                }
            )
        } else if let categoryId = navState.iPadTags.categoryID,
                  let category = library.categories(for: drive.id)[categoryId] {
            ScopedFileBrowserView(
                title: category.name,
                source: .category(category.id),
                drive: drive,
                router: router,
                scope: .tag,
                accentTint: Color(hex: category.color) ?? OrvianTheme.accent,
                emptyTitle: "Aucun élément",
                emptySymbol: "tag",
                emptyDescription: "Aucun fichier n'est associé à « \(category.name) ».",
                onOpenDirectory: { folder in
                    navState.tagsPath.append(TagRoute.folder(folder))
                }
            )
        } else if padTagsLayout == .grid && !categories.isEmpty {
            ScrollView {
                tagGrid(items: categories)
                    .padding(OrvianSpacing.lg)
            }
            .background { OrvianAmbientBackdrop() }
            .navigationTitle("Tags")
        } else {
            ContentUnavailableView(
                "Sélectionnez un tag",
                systemImage: "tag",
                description: Text("Choisissez un tag dans la barre latérale ou activez le croisement pour filtrer plusieurs tags.")
            )
            .background { OrvianAmbientBackdrop() }
        }
    }

    // MARK: - iPhone Navigation Stack

    private var iPhoneStackBody: some View {
        NavigationStack(path: $navState.tagsPath) {
            catalogueContent(isSidebar: false)
                .navigationTitle("Tags")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { catalogueToolbar }
                .navigationDestination(for: TagRoute.self) { route in
                    routeDestination(route)
                }
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: TagRoute) -> some View {
        switch route {
        case .category(let category):
            ScopedFileBrowserView(
                title: category.name,
                source: .category(category.id),
                drive: drive,
                router: router,
                scope: .tag,
                accentTint: Color(hex: category.color) ?? OrvianTheme.accent,
                emptyTitle: "Aucun élément",
                emptySymbol: "tag",
                emptyDescription: "Aucun fichier n'est associé à « \(category.name) ».",
                onOpenDirectory: { folder in
                    navState.tagsTrail.append(folder.name)
                    navState.tagsPath.append(TagRoute.folder(folder))
                }
            )
        case .intersection(let intersection):
            TagIntersectionView(
                drive: drive,
                intersection: intersection,
                router: router,
                onOpenDirectory: { folder in
                    navState.tagsTrail.append(folder.name)
                    navState.tagsPath.append(TagRoute.folder(folder))
                }
            )
        case .folder(let folder):
            DirectoryView(
                drive: drive,
                directory: folder,
                breadcrumb: [folder],
                router: router,
                allowsAddMenu: true,
                onOpenDirectory: { subfolder in
                    navState.tagsTrail.append(subfolder.name)
                    navState.tagsPath.append(TagRoute.folder(subfolder))
                }
            )
        }
    }

    // MARK: - Pigment Studio Catalogue

    @ViewBuilder
    private func catalogueContent(isSidebar: Bool) -> some View {
        ZStack(alignment: .bottom) {
            Group {
                if isLoading && categories.isEmpty {
                    ProgressView("Chargement des tags…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, categories.isEmpty {
                    ContentUnavailableView {
                        Label("Tags indisponibles", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Réessayer") {
                            Task { await loadTags(force: true) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if categories.isEmpty {
                    ContentUnavailableView {
                        Label("Aucun tag", systemImage: "tag")
                    } description: {
                        Text("Créez votre premier tag pour classer vos fichiers.")
                    } actions: {
                        Button("Créer un tag") {
                            showCreateSheet = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if !isSidebar && layoutBinding.wrappedValue == .grid && !isReordering {
                    ScrollView {
                        tagGrid(items: categories)
                            .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                            .padding(.vertical, OrvianSpacing.sm)
                            .padding(.bottom, phoneBottomChromeHeight + (navState.tagIntersection.isActive ? 88 : 16))
                    }
                    .refreshable { await loadTags(force: true) }
                } else {
                    tagList(items: categories)
                }
            }
            .searchable(text: $searchText, prompt: "Rechercher un tag")

            if navState.tagIntersection.isActive && !usesSplitLayout {
                intersectionBar
                    .padding(.horizontal, OrvianSpacing.md)
                    .padding(.bottom, phoneBottomChromeHeight + OrvianSpacing.xs)
            }
        }
        .background {
            OrvianAmbientBackdrop(grouped: isSidebar)
        }
    }

    private func tagList(items: [Category]) -> some View {
        List {
            if navState.tagIntersection.isActive && usesSplitLayout {
                Section {
                    HStack {
                        Text("\(navState.tagIntersection.selectedIDs.count) sélectionné(s)")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Button("Effacer") {
                            navState.tagIntersection.clear()
                        }
                        .font(.subheadline)
                    }
                }
            }

            ForEach(items) { category in
                let pigment = Color(hex: category.color) ?? OrvianTheme.accent
                let isSelectedForIntersection = navState.tagIntersection.selectedIDs.contains(category.id)
                let isCurrentPadSelection = usesSplitLayout && navState.iPadTags.categoryID == category.id

                Button {
                    if navState.tagIntersection.isEditing {
                        navState.tagIntersection.toggle(category.id)
                    } else {
                        open(category)
                    }
                } label: {
                    HStack(spacing: 12) {
                        if navState.tagIntersection.isEditing {
                            Image(systemName: isSelectedForIntersection ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isSelectedForIntersection ? OrvianTheme.accent : OrvianTheme.inkTertiary)
                        }
                        OrvianIconBadge(systemImage: "tag.fill", tint: pigment, size: 30)
                        Text(category.name)
                            .font(.body.weight(isCurrentPadSelection ? .semibold : .regular))
                            .foregroundStyle(OrvianTheme.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        if let uses = category.userUses {
                            Text("\(uses)")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(OrvianTheme.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(OrvianTheme.recessedSurface, in: Capsule())
                        }
                        if !usesSplitLayout && !navState.tagIntersection.isEditing {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(OrvianTheme.inkTertiary)
                        }
                    }
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(
                    isCurrentPadSelection
                        ? pigment.opacity(colorScheme == .dark ? 0.22 : 0.14)
                        : OrvianTheme.surface
                )
                .contextMenu {
                    tagContextMenu(for: category)
                }
            }
            .onMove(perform: isReordering ? moveCategories : nil)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, usesSplitLayout ? 16 : phoneBottomChromeHeight + 16, for: .scrollContent)
        .environment(\.editMode, .constant(isReordering ? .active : .inactive))
        .refreshable { await loadTags(force: true) }
    }

    private func tagGrid(items: [Category]) -> some View {
        let count = iPadLayout.isPad ? max(2, tagGridColumns + 1) : max(1, min(3, tagGridColumns))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: count)

        return LazyVGrid(columns: columns, spacing: 14) {
            ForEach(items) { category in
                let pigment = Color(hex: category.color) ?? OrvianTheme.accent
                let isIntersected = navState.tagIntersection.selectedIDs.contains(category.id)
                let shape = RoundedRectangle(cornerRadius: OrvianRadius.card, style: .continuous)

                Button {
                    if navState.tagIntersection.isEditing {
                        navState.tagIntersection.toggle(category.id)
                    } else {
                        open(category)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top) {
                            OrvianIconBadge(systemImage: "tag.fill", tint: pigment, size: 38)
                            Spacer()
                            if navState.tagIntersection.isEditing {
                                Image(systemName: isIntersected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isIntersected ? OrvianTheme.accent : OrvianTheme.inkTertiary)
                            } else if let uses = category.userUses {
                                Text("\(uses)")
                                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(OrvianTheme.inkPrimary)
                            }
                        }

                        Text(category.name)
                            .font(.headline)
                            .foregroundStyle(OrvianTheme.inkPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(OrvianSpacing.md)
                    .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                    .background {
                        ZStack(alignment: .topLeading) {
                            OrvianTheme.surface
                            RadialGradient(
                                colors: [
                                    pigment.opacity(colorScheme == .dark ? 0.24 : 0.14),
                                    .clear
                                ],
                                center: .topLeading,
                                startRadius: 6,
                                endRadius: 150
                            )
                        }
                        .clipShape(shape)
                    }
                    .overlay(
                        shape.strokeBorder(
                            isIntersected
                                ? AnyShapeStyle(OrvianTheme.accent)
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [pigment.opacity(0.45), OrvianTheme.hairline],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                ),
                            lineWidth: isIntersected ? 2.5 : 1
                        )
                    )
                    .shadow(
                        color: colorScheme == .light ? pigment.opacity(0.10) : .clear,
                        radius: 12,
                        y: 4
                    )
                    .contentShape(shape)
                }
                .buttonStyle(OrvianPressButtonStyle())
                .hoverEffect(.lift)
                .orvianScrollDepth()
                .contextMenu {
                    tagContextMenu(for: category)
                }
            }
        }
    }

    @ViewBuilder
    private func tagContextMenu(for category: Category) -> some View {
        Button {
            editorTarget = category
        } label: {
            Label("Modifier", systemImage: "pencil")
        }
        Button {
            navState.tagIntersection.toggle(category.id)
        } label: {
            Label("Croiser avec d'autres tags", systemImage: "point.3.connected.trianglepath.dotted")
        }
        if category.isPredefined != true {
            Button(role: .destructive) {
                deleteTarget = category
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
    }

    private var intersectionBar: some View {
        let selectedCats = categories.filter { navState.tagIntersection.selectedIDs.contains($0.id) }
        return HStack(spacing: 12) {
            HStack(spacing: -4) {
                ForEach(selectedCats.prefix(4)) { cat in
                    Circle()
                        .fill(Color(hex: cat.color) ?? OrvianTheme.accent)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(OrvianTheme.surface, lineWidth: 1.5))
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Croisement")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrvianTheme.inkSecondary)
                Text("\(navState.tagIntersection.selectedIDs.count) tag(s) choisi(s)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .contentTransition(.numericText())
            }
            Spacer()
            Button("Annuler") {
                navState.tagIntersection.clear()
            }
            .font(.subheadline)
            .frame(minHeight: 40)

            Button("Croiser") {
                let intersection = TagIntersection(navState.tagIntersection.selectedIDs)
                navState.tagIntersection.finish()
                navState.tagsPath = NavigationPath([TagRoute.intersection(intersection)])
            }
            .buttonStyle(.borderedProminent)
            .disabled(navState.tagIntersection.selectedIDs.count < 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .orvianGlass(in: Capsule())
        .shadow(color: Color.black.opacity(0.18), radius: 18, y: 6)
    }

    @ToolbarContentBuilder
    private var catalogueToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                navState.tagIntersection.toggleMode()
            } label: {
                Image(systemName: navState.tagIntersection.isActive
                      ? "line.3.horizontal.decrease.circle.fill"
                      : "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(navState.tagIntersection.isActive ? OrvianTheme.accent : .primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Croiser plusieurs tags")

            if !usesSplitLayout {
                FilePresentationToggle(presentation: layoutBinding)
            }

            Menu {
                Button {
                    showCreateSheet = true
                } label: {
                    Label("Nouveau tag", systemImage: "plus")
                }
                Button {
                    isReordering.toggle()
                } label: {
                    Label(isReordering ? "Terminer le tri" : "Réorganiser les tags", systemImage: "arrow.up.arrow.down")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Options des tags")
        }
    }

    // MARK: - Protected Navigation Contract (`test_protected_navigation.py`)

    private func open(_ category: Category) {
        if iPadLayout.isPad {
            navState.tagIntersection.clear()
            padNavigation.select(category.id)
        } else {
            push(category)
        }
    }

    private func push(_ category: Category) {
        navState.tagsTrail = [category.name]
        navState.tagsPath = NavigationPath([TagRoute.category(category)])
    }

    // MARK: - Data Actions

    private func loadTags(force: Bool) async {
        isLoading = true
        errorMessage = nil
        do {
            if force {
                _ = try await library.refresh(for: drive.id)
            } else {
                try await library.requireLoaded(for: drive.id)
            }
            orderedIDs = TagOrderStore.order(for: drive.id) ?? []
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func moveCategories(from offsets: IndexSet, to destination: Int) {
        var ids = categories.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        orderedIDs = ids
        TagOrderStore.save(ids, driveId: drive.id)
    }

    private func deleteCategory(_ category: Category) {
        Task {
            do {
                try await service.deleteCategory(driveId: drive.id, categoryId: category.id)
                library.remove(categoryId: category.id, for: drive.id)
                if navState.iPadTags.categoryID == category.id {
                    padNavigation.select(nil)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct TagEditModal: View {
    let driveId: Int
    let existing: Category?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var selectedColor: Color
    @State private var isSaving = false
    @State private var errorMessage: String?

    private let service = KDriveService()

    init(driveId: Int, existing: Category?, onSaved: @escaping () -> Void) {
        self.driveId = driveId
        self.existing = existing
        self.onSaved = onSaved
        self._name = State(initialValue: existing?.name ?? "")
        self._selectedColor = State(initialValue: Color(hex: existing?.color) ?? OrvianTheme.accent)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") {
                    TextField("Nom du tag", text: $name)
                }
                Section("Couleur") {
                    ColorPicker("Couleur du pigment", selection: $selectedColor, supportsOpacity: false)
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(existing == nil ? "Nouveau tag" : "Modifier le tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        save()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
        .presentationSizing(.form)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSaving else { return }
        let hex = selectedColor.toHex() ?? "#0066FF"
        isSaving = true
        errorMessage = nil
        Task {
            do {
                if let existing {
                    try await service.updateCategory(
                        driveId: driveId,
                        categoryId: existing.id,
                        name: trimmed,
                        color: hex
                    )
                    CategoryLibrary.shared.upsert(
                        Category(
                            id: existing.id,
                            name: trimmed,
                            color: hex,
                            isPredefined: existing.isPredefined,
                            userUses: existing.userUses
                        ),
                        for: driveId
                    )
                } else {
                    try await service.createCategory(
                        driveId: driveId,
                        name: trimmed,
                        color: hex
                    )
                }
                onSaved()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}

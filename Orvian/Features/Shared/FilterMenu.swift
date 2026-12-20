import SwiftUI

/// Panneau de filtres partagé par les grilles iPhone et iPad, sans sous-menu.
/// Le popover reste ouvert pour ajuster plusieurs critères ; en largeur
/// compacte, il devient une feuille. Le contenu suit les tailles de texte
/// système et passe en une colonne aux tailles d'accessibilité.
struct FilterMenu: View {
    @Binding var filters: FileFilters
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.interfaceStyle) private var interfaceStyle
    @Environment(\.obsidienneDock) private var obsidienneDock
    @Environment(\.isActiveTab) private var isActiveTab
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsPadFilters = false

    private var filterWidth: CGFloat? {
        guard iPadLayout.isPad else { return nil }
        return dynamicTypeSize.isAccessibilitySize ? 360 : 320
    }

    private var sortColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6),
              count: dynamicTypeSize.isAccessibilitySize ? 1 : 3)
    }

    var body: some View {
        Button { showsPadFilters.toggle() } label: { filterIcon }
            .popover(isPresented: $showsPadFilters) { padFilters }
            .accessibilityLabel("Filtres")
            .accessibilityHint("Trier et filtrer la liste")
            .onAppear {
                if isActiveTab { obsidienneDock?.hasActiveFilters = filters.isActive }
            }
            .onChange(of: filters.isActive) { _, active in
                if isActiveTab { obsidienneDock?.hasActiveFilters = active }
            }
            .onChange(of: isActiveTab) { _, active in
                if active { obsidienneDock?.hasActiveFilters = filters.isActive }
            }
            .onChange(of: obsidienneDock?.filterRequestCount) { _, _ in
                guard isActiveTab else { return }
                showsPadFilters = true
            }
    }

    private var filterIcon: some View {
        Image(systemName: filters.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            .contentTransition(.symbolEffect(.replace))
    }

    private var padFilters: some View {
        ViewThatFits(in: .vertical) {
            padFilterContent
            ScrollView { padFilterContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity)
        .frame(width: filterWidth)
        .presentationCompactAdaptation(.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("browser.filter.panel")
    }

    private var padFilterContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Filtres").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if filters.isActive {
                    Button(role: .destructive) { filters = FileFilters() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Réinitialiser les filtres")
                }
                Button { showsPadFilters = false } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Fermer les filtres")
            }
            Text("Trier par").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: sortColumns, spacing: 6) {
                ForEach(FileFilters.SortMode.allCases) { mode in
                    sortButton(mode)
                }
            }
            if filters.sort != .original {
                Divider()
                directionChoices
            }
            Divider()
            Text("Orientation vidéo").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: symbolColumns(minimum: 88), spacing: 8) {
                ForEach(FileFilters.Orientation.allCases) { orientation in
                    padSymbol(orientation.title, symbol: orientation.symbol(selected: filters.orientation == orientation),
                              selected: filters.orientation == orientation) { select(orientation: orientation) }
                }
            }
            Button {
                highResolutionBinding.wrappedValue.toggle()
            } label: {
                HStack(spacing: 8) {
                    Label("Vidéos 4K et plus", systemImage: "4k.tv")
                    if filters.highResolutionVideosOnly { Image(systemName: "checkmark") }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)
                .background(filters.highResolutionVideosOnly ? CloudPalette.accentColor(for: interfaceStyle).opacity(0.14) : Color.clear,
                            in: RoundedRectangle(cornerRadius: DS.chipRadius))
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(filters.highResolutionVideosOnly ? .isSelected : [])
            Divider()
            Text("Afficher").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: symbolColumns(minimum: dynamicTypeSize.isAccessibilitySize ? 120 : 52), spacing: 8) {
                ForEach(FileFilters.MediaFilter.allCases) { media in
                    padSymbol(media.title, symbol: media.symbol(selected: filters.media == media),
                              selected: filters.media == media) { mediaBinding.wrappedValue = media }
                }
            }
        }
        .pressable(0.97)
        .font(.body)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .animation(Motion.animation(.snappy(duration: 0.2)), value: filters)
    }

    @ViewBuilder
    private var directionChoices: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) {
                ForEach(FileFilters.Direction.allCases) { direction in
                    padChoice(direction.title, symbol: direction.symbol, selected: filters.direction == direction) {
                        filters.direction = direction
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                ForEach(FileFilters.Direction.allCases) { direction in
                    padChoice(direction.title, symbol: direction.symbol, selected: filters.direction == direction) {
                        filters.direction = direction
                    }
                }
            }
        }
    }

    private func symbolColumns(minimum: CGFloat) -> [GridItem] {
        [GridItem(.adaptive(minimum: minimum), spacing: 8)]
    }

    @ViewBuilder
    private func sortButton(_ mode: FileFilters.SortMode) -> some View {
        let selected = filters.sort == mode
        Button {
            filters.sort = mode
        } label: {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 10) {
                        Image(systemName: mode.symbol)
                        Text(sortButtonTitle(mode))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if selected { Image(systemName: "checkmark") }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: mode.symbol)
                        Text(sortButtonTitle(mode))
                            .font(.callout)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(minHeight: 48)
            .padding(.vertical, 4)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear,
                        in: RoundedRectangle(cornerRadius: DS.chipRadius))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sortButtonTitle(_ mode: FileFilters.SortMode) -> String {
        switch mode {
        case .original: return "Original"
        case .modifiedDate: return "Modifié"
        case .addedDate: return "Importé"
        case .type: return "Type"
        case .size: return "Taille"
        case .duration: return "Durée"
        }
    }

    private func padChoice(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: symbol)
                Spacer(minLength: 4)
                if selected { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear,
                        in: RoundedRectangle(cornerRadius: DS.chipRadius))
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func padSymbol(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? Color.accentColor.opacity(0.12) : .clear,
                            in: RoundedRectangle(cornerRadius: DS.chipRadius))
                .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Sélection exclusive : retaper le logo actif retire l'orientation.
    /// Choisir une orientation bascule l'affichage sur les vidéos, car les
    /// orientations ne concernent ni les images, ni les dossiers, ni les
    /// autres fichiers.
    private func select(orientation: FileFilters.Orientation) {
        guard filters.orientation != orientation else {
            filters.orientation = nil
            return
        }
        filters.orientation = orientation
        if filters.media == .images || filters.media == .folders || filters.media == .other {
            filters.media = .videos
        }
    }

    /// Activer « 4K+ » bascule l'affichage sur les vidéos (même couplage que
    /// l'ancien panneau).
    private var highResolutionBinding: Binding<Bool> {
        Binding(
            get: { filters.highResolutionVideosOnly },
            set: { isOn in
                filters.highResolutionVideosOnly = isOn
                if isOn {
                    filters.media = .videos
                }
            }
        )
    }

    /// Choisir « Images », « Dossiers » ou « Autres » retire les critères
    /// vidéo devenus sans objet (orientation, 4K+). Choisir « Dossiers »
    /// retire aussi un éventuel ancien critère `filesOnly`, toujours pris en
    /// charge par le modèle mais plus proposé dans ce menu.
    private var mediaBinding: Binding<FileFilters.MediaFilter> {
        Binding(
            get: { filters.media },
            set: { media in
                filters.media = media
                if media == .images || media == .folders || media == .other {
                    filters.orientation = nil
                    filters.highResolutionVideosOnly = false
                }
                if media == .folders {
                    filters.filesOnly = false
                }
            }
        )
    }
}

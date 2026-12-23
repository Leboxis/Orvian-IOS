import SwiftUI

/// Barre d'outils supérieure droite adaptée aux 3 dispositions :
/// - B (`files`)  : Sélectionner + menu « … » (Hasard, Filtres, Grille/Liste, Recherche)
/// - C (`thumb`)  : Sélectionner uniquement (tout le reste est dans la barre basse pouce)
/// - D (`photos`) : pilule Sélectionner + menu « … » (Hasard, Filtres, Grille/Liste)
struct BrowserToolbar: ToolbarContent {
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.layoutMode) private var layoutMode
    let canOpenRandom: Bool
    let canSelect: Bool
    let onRandom: () -> Void
    let onSelect: () -> Void
    var onOpenFilters: (() -> Void)? = nil
    var onTogglePresentation: (() -> Void)? = nil
    var presentationLabel: String = "Grille / Liste"
    var presentationSymbol: String = "square.grid.2x2"
    var onToggleSearch: (() -> Void)? = nil

    var body: some ToolbarContent {
        switch layoutMode {
        case .files:
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(action: onSelect) {
                    Label("Sélectionner", systemImage: "checkmark.circle")
                }
                .labelStyle(.iconOnly)
                .disabled(!canSelect)
                .accessibilityIdentifier("browser.select")
                .xTopPill()

                moreMenu
            }
        case .thumb:
            ToolbarItem(placement: .topBarTrailing) {
                Button("Sélectionner", action: onSelect)
                    .disabled(!canSelect)
                    .accessibilityIdentifier("browser.select")
            }
        case .photos:
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Sélectionner", action: onSelect)
                    .disabled(!canSelect)
                    .accessibilityIdentifier("browser.select")
                    .xTopPillCapsule()

                moreMenu
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button(action: onRandom) {
                Label("Ouvrir au hasard", systemImage: "dice")
            }
            .disabled(!canOpenRandom)
            .accessibilityIdentifier("browser.random")

            if let onOpenFilters {
                Button(action: onOpenFilters) {
                    Label("Filtres et tri", systemImage: "line.3.horizontal.decrease.circle")
                }
            }

            if let onTogglePresentation {
                Button(action: onTogglePresentation) {
                    Label(presentationLabel, systemImage: presentationSymbol)
                }
            }

            if let onToggleSearch {
                Button(action: onToggleSearch) {
                    Label("Rechercher", systemImage: "magnifyingglass")
                }
            }
        } label: {
            Label("Plus d’options", systemImage: "ellipsis.circle")
        }
        .labelStyle(.iconOnly)
        .accessibilityLabel("Plus d’options")
        .xTopPill()
    }
}

/// Contrôles flottants inférieurs partagés par `DirectoryView` et `FavoritesView`
/// sur iPhone :
/// - C (`thumb`)  : pilule Recherche + Filtres + Hasard (+ Ajouter)
/// - D (`photos`) : capsule compacte centrée (Recherche · | · Filtres · | · Ajouter)
struct BrowserBottomControls<FilterControl: View, AddControl: View>: View {
    let layoutMode: AppLayoutMode
    let canOpenRandom: Bool
    let showsSearch: Bool
    let showsAdd: Bool
    let onSearch: () -> Void
    let onRandom: () -> Void
    @ViewBuilder let filterControl: () -> FilterControl
    @ViewBuilder let addControl: () -> AddControl

    var body: some View {
        switch layoutMode {
        case .files:
            EmptyView()
        case .thumb:
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if showsSearch {
                        Button(action: onSearch) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.footnote.weight(.medium))
                                Text("Rechercher…")
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .frame(maxWidth: .infinity)
                        }
                        .floatingChrome(Capsule(), interactive: true)
                        .accessibilityLabel("Rechercher")
                    }

                    filterControl()
                        .frame(width: 44, height: 44)
                        .floatingChrome(Circle(), interactive: true)

                    Button(action: onRandom) {
                        Image(systemName: "dice")
                            .font(.body.weight(.medium))
                            .frame(width: 44, height: 44)
                    }
                    .disabled(!canOpenRandom)
                    .floatingChrome(Circle(), interactive: true)
                    .accessibilityLabel("Ouvrir un fichier au hasard")

                    if showsAdd {
                        addControl()
                            .frame(width: 44, height: 44)
                            .floatingChrome(Circle(), interactive: true)
                            .accessibilityLabel("Ajouter ou importer")
                    }
                }
            }
            .padding(.horizontal, DS.gridMargin)
            .padding(.bottom, DS.contentBottomInset)
        case .photos:
            HStack(spacing: 0) {
                if showsSearch {
                    Button(action: onSearch) {
                        Image(systemName: "magnifyingglass")
                            .font(.callout.weight(.medium))
                            .frame(width: 44, height: 40)
                    }
                    .accessibilityLabel("Rechercher")
                    divider
                }

                filterControl()
                    .frame(width: 44, height: 40)

                if showsAdd {
                    divider
                    addControl()
                        .frame(width: 44, height: 40)
                        .accessibilityLabel("Ajouter ou importer")
                }
            }
            .padding(.horizontal, 6)
            .floatingChrome(Capsule(), interactive: true)
            .padding(.bottom, DS.contentBottomInset)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 0.75, height: 18)
    }
}

/// Barre d'actions de sélection en bas de l'écran sur iPhone (Liquid Glass
/// natif via `.bottomBar`), façon Photos / Fichiers iOS 26.
struct BrowserSelectionBottomActions: View {
    let allFavorites: Bool
    let disabled: Bool
    let moveDisabled: Bool
    let deleteDisabled: Bool
    let onToggleFavorite: () -> Void
    let onTag: () -> Void
    let onMove: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            Button(action: onToggleFavorite) {
                Label(allFavorites ? "Retirer" : "Favori",
                      systemImage: allFavorites ? "star.slash" : "star")
            }
            .disabled(disabled)

            Spacer()

            Button(action: onTag) {
                Label("Tag", systemImage: "tag")
            }
            .disabled(disabled)

            Spacer()

            Button(action: onMove) {
                Label("Déplacer", systemImage: "folder")
            }
            .disabled(moveDisabled)

            Spacer()

            Button(role: .destructive, action: onDelete) {
                Label("Supprimer", systemImage: "trash")
            }
            .disabled(deleteDisabled)
        }
        .labelStyle(.iconOnly)
    }
}

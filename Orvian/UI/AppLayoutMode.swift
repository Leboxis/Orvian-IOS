import SwiftUI

/// Disposition globale de l'application (onglets, menus et boutons),
/// sélectionnable à chaud dans Réglages.
enum AppLayoutMode: String, CaseIterable, Identifiable {
    static let storageKey = "appLayoutMode"

    /// Proposition B : App Fichiers iOS 26 — 4 onglets + bouton Recherche séparé.
    case files = "B"
    /// Proposition C : Pouce / une main — 4 onglets + barre d'actions en bas.
    case thumb = "C"
    /// Proposition D : Galerie Photos iOS 26 — grille serrée sans texte média + capsule basse.
    case photos = "D"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .files: return "App Fichiers (B)"
        case .thumb: return "Une main (C)"
        case .photos: return "Galerie Photos (D)"
        }
    }

    var shortTitle: String {
        switch self {
        case .files: return "Fichiers"
        case .thumb: return "Une main"
        case .photos: return "Photos"
        }
    }

    var subtitle: String {
        switch self {
        case .files: return "4 onglets + Recherche iOS 26, toolbar + · Sélectionner · …"
        case .thumb: return "4 onglets, barre Recherche / Filtres / Hasard / + au pouce"
        case .photos: return "4 onglets, grille serrée sans texte média, capsule basse"
        }
    }

    var symbol: String {
        switch self {
        case .files: return "folder"
        case .thumb: return "hand.tap"
        case .photos: return "photo.on.rectangle"
        }
    }

    /// Ordre des onglets principaux de chaque disposition.
    var tabOrder: [AppTab] {
        switch self {
        case .files: return [.home, .favorites, .tag, .profile]
        case .thumb: return [.home, .tag, .favorites, .profile]
        case .photos: return [.tag, .favorites, .home, .profile]
        }
    }

    var accountTitle: String {
        self == .thumb ? "Compte" : "Profil"
    }

    var hasSearchTab: Bool {
        self == .files
    }
}

extension EnvironmentValues {
    @Entry var layoutMode: AppLayoutMode = .files
    @Entry var openSettings: (() -> Void)? = nil
}

/// Sélecteur de disposition (B / C / D) affiché dans Réglages.
struct AppLayoutModeSection: View {
    @AppStorage(AppLayoutMode.storageKey) private var layoutMode: AppLayoutMode = .files

    var body: some View {
        Section {
            ForEach(AppLayoutMode.allCases) { mode in
                let isSelected = layoutMode == mode
                Button {
                    withAnimation(Motion.animation(.spring(response: 0.34, dampingFraction: 0.84))) {
                        layoutMode = mode
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mode.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                            .frame(width: 34, height: 34)
                            .background(
                                isSelected ? Color.accentColor : Color.accentColor.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: DS.chipRadius, style: .continuous)
                            )
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(mode.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        } header: {
            Text("Disposition")
        } footer: {
            Text("Change immédiatement la barre d’onglets, la place des menus, des boutons, de la recherche et le style de grille.")
        }
    }
}

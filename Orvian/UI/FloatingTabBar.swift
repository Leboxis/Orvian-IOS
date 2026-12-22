import SwiftUI

// Les barres d'onglets sont celles du système (`PhoneTabView`, `IPadTabView`).
// Ce fichier garde la définition des onglets.

/// Onglets de l'application (les dispositions B, C et D définissent l'ordre actif).
enum AppTab: String, CaseIterable, Identifiable {
    static let presentationOrder: [AppTab] = [.home, .favorites, .tag, .profile]
    case settings
    case tag
    case home
    case favorites
    case profile
    case search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settings: return "Réglages"
        case .tag: return "Tags"
        case .home: return "Accueil"
        case .favorites: return "Favoris"
        case .profile: return "Profil"
        case .search: return "Recherche"
        }
    }

    var symbol: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag"
        case .home: return "house"
        case .favorites: return "star"
        case .profile: return "person.crop.circle"
        case .search: return "magnifyingglass"
        }
    }

    var symbolFilled: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag.fill"
        case .home: return "house.fill"
        case .favorites: return "star.fill"
        case .profile: return "person.crop.circle.fill"
        case .search: return "magnifyingglass"
        }
    }

    func symbolName(selected: Bool) -> String {
        selected ? symbolFilled : symbol
    }
}

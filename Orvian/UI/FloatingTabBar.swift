import SwiftUI

// Les barres d'onglets sont celles du système (`PhoneTabView`, `IPadTabView`).
// Ce fichier ne garde que la définition des onglets et leur ordre protégé.

/// Onglets de l'application, de gauche à droite dans la barre.
enum AppTab: String, CaseIterable, Identifiable {
    static let presentationOrder: [AppTab] = [.settings, .tag, .home, .favorites, .profile]
    case settings
    case tag
    case home
    case favorites
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settings: return "Réglages"
        case .tag: return "Tags"
        case .home: return "Accueil"
        case .favorites: return "Favoris"
        case .profile: return "Profil"
        }
    }

    var symbol: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag"
        case .home: return "house"
        case .favorites: return "star"
        case .profile: return "person.crop.circle"
        }
    }

    var symbolFilled: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag.fill"
        case .home: return "house.fill"
        case .favorites: return "star.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }

    func symbolName(selected: Bool) -> String {
        selected ? symbolFilled : symbol
    }
}

import SwiftUI

/// Police Archivo (SIL OFL 1.1, Omnibus-Type), choisie à la place de Chirp,
/// propriétaire de X. Les graisses statiques sont instanciées depuis la police
/// variable officielle Google Fonts, déclarées dans Info.plist (UIAppFonts) et
/// livrées dans Resources/Fonts avec leur licence (OFL.txt).
///
/// `relativeTo:` conserve la mise à l'échelle Dynamic Type du style de texte
/// système équivalent.
enum AppFont {
    enum Weight {
        case regular, medium, semibold, bold

        var postScriptName: String {
            switch self {
            case .regular: return "Archivo-Regular"
            case .medium: return "Archivo-Medium"
            case .semibold: return "Archivo-SemiBold"
            case .bold: return "Archivo-Bold"
            }
        }
    }

    static func archivo(
        _ size: CGFloat,
        weight: Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: style)
    }
}

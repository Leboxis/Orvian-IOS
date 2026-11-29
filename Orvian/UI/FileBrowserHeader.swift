import SwiftUI

/// Place le résumé/fil d'Ariane dans la barre d'outils système sur iPad (aligné
/// verticalement avec les commandes) et en bandeau discret sous la barre sur iPhone.
struct FileBrowserHeader<HeaderContent: View>: ViewModifier {
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let headerContent: () -> HeaderContent

    init(@ViewBuilder content: @escaping () -> HeaderContent) {
        self.headerContent = content
    }

    private var usesToolbarPlacement: Bool {
        iPadLayout.isPad || horizontalSizeClass == .regular
    }

    func body(content: Content) -> some View {
        if usesToolbarPlacement {
            content
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        headerContent()
                    }
                }
        } else {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        headerContent()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, OrvianSpacing.md)
                            .padding(.vertical, 6)
                        Divider().overlay(OrvianTheme.hairline)
                    }
                    .background(OrvianTheme.canvas)
                }
        }
    }
}

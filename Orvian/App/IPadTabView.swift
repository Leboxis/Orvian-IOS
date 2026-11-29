import SwiftUI

/// Chaque onglet natif isole sa pile et ses commandes des autres onglets.
struct IPadTabView<Content: View>: View {
    @Binding private var selection: AppTab
    private let content: (AppTab) -> Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var width: CGFloat = 0

    init(selection: Binding<AppTab>, @ViewBuilder content: @escaping (AppTab) -> Content) {
        self._selection = selection
        self.content = content
    }

    var body: some View {
        // iPadOS 18+ place la barre native en haut dès que la largeur est
        // regular. Forcer la classe compacte sur le TabView restaure la barre
        // native en bas ; chaque onglet récupère ensuite la classe d'origine
        // pour que les grilles et colonnes iPad ne basculent pas en iPhone.
        let contentSizeClass = horizontalSizeClass
        TabView(selection: $selection) {
            Tab(AppTab.settings.title, image: AppTab.settings.tablerAssetName(selected: false), value: AppTab.settings) {
                content(.settings)
                    .environment(\.horizontalSizeClass, contentSizeClass)
            }
            Tab(AppTab.tag.title, image: AppTab.tag.tablerAssetName(selected: false), value: AppTab.tag) {
                content(.tag)
                    .environment(\.horizontalSizeClass, contentSizeClass)
            }
            Tab(AppTab.home.title, image: AppTab.home.tablerAssetName(selected: false), value: AppTab.home) {
                content(.home)
                    .environment(\.horizontalSizeClass, contentSizeClass)
            }
            Tab(AppTab.favorites.title, image: AppTab.favorites.tablerAssetName(selected: false), value: AppTab.favorites) {
                content(.favorites)
                    .environment(\.horizontalSizeClass, contentSizeClass)
            }
            Tab(AppTab.profile.title, image: AppTab.profile.tablerAssetName(selected: false), value: AppTab.profile) {
                content(.profile)
                    .environment(\.horizontalSizeClass, contentSizeClass)
            }
        }
        .tabViewStyle(.tabBarOnly)
        .environment(\.horizontalSizeClass, .compact)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(width - newWidth) > 0.5 { width = newWidth }
        }
        .environment(\.iPadLayout, IPadLayout(isPad: true, width: width, largeText: dynamicTypeSize.isAccessibilitySize))
    }
}

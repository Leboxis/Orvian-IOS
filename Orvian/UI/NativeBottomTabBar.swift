import SwiftUI
import UIKit

/// Barre d'onglets native (`UITabBar`) posée en bas de l'écran iPad.
///
/// `UITabBarController` remonte sa barre en haut sur iPadOS 18+ dès que la
/// classe de taille est regular ; forcer tout le contenu en compact faisait
/// tomber les barres d'outils dans le menu « … ». Un `UITabBar` autonome est
/// un contrôle UIKit natif qui reste là où on le place, sans changer la
/// classe de taille de la navigation du contenu.
struct NativeBottomTabBar: UIViewRepresentable {
    @Binding var selection: AppTab
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar()
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance
        bar.tintColor = UIColor(Color.accentColor)
        bar.delegate = context.coordinator
        bar.items = AppTab.presentationOrder.map { tab in
            UITabBarItem(
                title: tab.title,
                image: UIImage(named: tab.tablerAssetName(selected: false)) ?? UIImage(systemName: tab.symbol),
                selectedImage: UIImage(named: tab.tablerAssetName(selected: true)) ?? UIImage(systemName: tab.symbolFilled)
            )
        }
        select(selection, in: bar)
        return bar
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        context.coordinator.parent = self
        bar.tintColor = UIColor(Color.accentColor)
        select(selection, in: bar)
    }

    private func select(_ tab: AppTab, in bar: UITabBar) {
        guard let index = AppTab.presentationOrder.firstIndex(of: tab),
              let items = bar.items,
              items.indices.contains(index) else { return }
        if bar.selectedItem !== items[index] {
            bar.selectedItem = items[index]
        }
    }

    final class Coordinator: NSObject, UITabBarDelegate {
        var parent: NativeBottomTabBar

        init(_ parent: NativeBottomTabBar) {
            self.parent = parent
        }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard let index = tabBar.items?.firstIndex(where: { $0 === item }),
                  AppTab.presentationOrder.indices.contains(index) else { return }
            let tab = AppTab.presentationOrder[index]
            if tab == parent.selection {
                parent.onReselect?(tab)
            } else {
                parent.onSelect?(tab)
                parent.selection = tab
            }
        }
    }
}

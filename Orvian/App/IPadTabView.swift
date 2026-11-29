import SwiftUI

/// Conteneur d'onglets iPadOS 26 : barre supérieure / barre latérale adaptative
/// respectant strictement l'ordre protégé `settings, tag, home, favorites, profile`.
struct IPadTabView<Content: View>: View {
    @Binding var selection: AppTab
    var drive: Drive? = nil
    @ViewBuilder let content: (AppTab) -> Content

    @AppStorage("iPadTabBarAtBottom") private var iPadTabBarAtBottom = false

    var body: some View {
        tabView
            .tint(OrvianTheme.accent)
    }

    @ViewBuilder
    private var tabView: some View {
        let base = TabView(selection: $selection) {
            Tab(AppTab.settings.title, systemImage: AppTab.settings.symbol, value: AppTab.settings) {
                content(.settings)
            }
            Tab(AppTab.tag.title, systemImage: AppTab.tag.symbol, value: AppTab.tag) {
                content(.tag)
            }
            Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                content(.home)
            }
            Tab(AppTab.favorites.title, systemImage: AppTab.favorites.symbol, value: AppTab.favorites) {
                content(.favorites)
            }
            Tab(AppTab.profile.title, systemImage: AppTab.profile.symbol, value: AppTab.profile) {
                content(.profile)
            }
        }

        if iPadTabBarAtBottom {
            base
                .tabViewStyle(.tabBarOnly)
        } else if let drive {
            base
                .tabViewStyle(.sidebarAdaptable)
                .tabViewSidebarHeader {
                    PadSidebarHeader(drive: drive)
                }
        } else {
            base
                .tabViewStyle(.sidebarAdaptable)
        }
    }
}

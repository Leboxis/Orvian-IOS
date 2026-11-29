import SwiftUI

/// Bouton Liquid Glass clair pour la visionneuse sombre plein écran.
struct MediaChromeButton: View {
    let systemImage: String
    let label: String
    var tint: Color = .white
    var isProminent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .orvianGlass(
                    in: Circle(),
                    clearOverMedia: true,
                    tint: isProminent ? OrvianTheme.accent : nil
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(label)
    }
}

/// Conteneur pilule Liquid Glass clair utilisé pour les commandes groupées de la visionneuse.
struct MediaChromePill<Content: View>: View {
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        HStack(spacing: 4) {
            content()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .orvianGlass(in: Capsule(), clearOverMedia: true)
    }
}

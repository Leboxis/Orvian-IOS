import SwiftUI
import UIKit

/// Pastille de titre copiable, partagée par la visionneuse d'images et le
/// lecteur vidéo. Le tap copie le nom dans le presse-papiers et affiche
/// brièvement « Copié ». L'état et la tâche de réinitialisation, auparavant
/// recopiés dans chaque vue, vivent ici.
struct MediaTitlePill: View {
    let name: String
    var isSubtle = false
    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button {
            UIPasteboard.general.string = name
            copied = true
            scheduleReset()
        } label: {
            Group {
                if copied {
                    Label("Copié", systemImage: "doc.on.doc")
                        .font(.footnote.weight(.medium))
                } else {
                    Text(name)
                        .font(isSubtle ? .footnote.weight(.medium) : .body.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .foregroundStyle(.white.opacity(isSubtle ? 0.7 : 1))
            .padding(.horizontal, isSubtle ? 0 : 14)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity, alignment: isSubtle ? .leading : .center)
            .mediaControlGlass(Capsule(), isSubtle: isSubtle)
            .contentShape(Capsule())
        }
        .pressable(0.98)
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityLabel(copied ? "Nom copié" : name)
        .accessibilityHint("Copier le nom du fichier")
        .onChange(of: name) { _, _ in
            // Changement de média : l'accusé « Copié » ne doit pas suivre.
            resetTask?.cancel()
            copied = false
        }
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private func scheduleReset() {
        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.animation(.easeInOut(duration: 0.2))) {
                copied = false
            }
        }
    }
}

/// Étoile favori, apparence et mise à jour optimiste identiques dans la
/// visionneuse d'images et le lecteur vidéo.
struct MediaFavoriteButton: View {
    let isFavorite: Bool
    var isDisabled: Bool = false
    var isSubtle = false
    let action: () -> Void
    @Environment(\.interfaceStyle) private var interfaceStyle

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.callout.weight(.medium))
                .foregroundStyle(isFavorite ? (interfaceStyle.isCloud ? CloudPalette.accent : Color.yellow) : Color.white.opacity(isSubtle ? 0.7 : 1))
                .symbolEffect(.bounce, value: isFavorite)
                .frame(width: 44, height: 44)
                .mediaControlGlass(Circle(), isSubtle: isSubtle)
        }
        .pressable(0.92)
        .disabled(isDisabled)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isFavorite)
        .accessibilityLabel(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
    }
}

/// Bouton d'ouverture de l'éditeur de tags, apparence identique dans la
/// visionneuse d'images et le lecteur vidéo.
struct MediaTagButton: View {
    var isSubtle = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "tag")
                .font(.callout.weight(.medium))
                .foregroundStyle(.white.opacity(isSubtle ? 0.7 : 1))
                .frame(width: 44, height: 44)
                .mediaControlGlass(Circle(), isSubtle: isSubtle)
        }
        .pressable(0.92)
        .accessibilityLabel("Appliquer un tag")
    }
}

private extension View {
    func mediaControlGlass<S: InsettableShape>(_ shape: S, isSubtle: Bool) -> some View {
        modifier(MediaControlChrome(shape: shape, isSubtle: isSubtle))
    }
}

private struct MediaControlChrome<S: InsettableShape>: ViewModifier {
    let shape: S
    let isSubtle: Bool
    @Environment(\.interfaceStyle) private var interfaceStyle

    func body(content: Content) -> some View {
        if isSubtle {
            content
        } else if interfaceStyle.isCloud {
            content
                .background(CloudPalette.card.opacity(0.9), in: shape)
                .overlay {
                    shape.strokeBorder(CloudPalette.control, lineWidth: 1)
                }
        } else {
            content.floatingChrome(shape, interactive: true)
        }
    }
}

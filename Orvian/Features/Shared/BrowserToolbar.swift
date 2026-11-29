import SwiftUI

/// Commandes principales des navigateurs (Accueil, Favoris, Tags).
/// Contrat protégé : Hasard à gauche, Sélectionner à droite, séparés (jamais dans un Menu).
struct BrowserToolbar: View {
    var selectionMode: Bool
    var canSelect: Bool
    var canRandom: Bool
    let onRandom: () -> Void
    let onSelect: () -> Void

    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onRandom) {
                Image(systemName: "shuffle")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .disabled(!canRandom || selectionMode)
            .accessibilityLabel("Ouvrir un fichier au hasard")
            .accessibilityIdentifier("toolbar.random")

            Button(action: onSelect) {
                if selectionMode {
                    Text("Terminer")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(OrvianTheme.accent)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                } else {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .symbolEffect(.bounce, value: selectionMode)
                        .symbolEffectsRemoved(reduceMotion)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .disabled(!canSelect && !selectionMode)
            .sensoryFeedback(.selection, trigger: selectionMode) { _, _ in hapticsEnabled }
            .accessibilityLabel(selectionMode ? "Terminer la sélection" : "Sélectionner")
            .accessibilityIdentifier("toolbar.select")
        }
    }
}

import SwiftUI

/// Bascule entre vue Grille et vue Liste, persistée par onglet.
struct FilePresentationToggle: View {
    @Binding var presentation: FilePresentation

    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    var body: some View {
        Button {
            withAnimation(Motion.animation(Motion.snappy)) {
                presentation = (presentation == .grid) ? .list : .grid
            }
        } label: {
            Image(systemName: presentation == .grid ? "list.bullet" : "square.grid.2x2")
                .font(.system(size: 16, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .sensoryFeedback(.selection, trigger: presentation) { _, _ in hapticsEnabled }
        .accessibilityLabel(presentation == .grid ? "Passer en affichage liste" : "Passer en affichage grille")
    }
}

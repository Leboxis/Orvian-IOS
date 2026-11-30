import SwiftUI

/// Bulle flottante compacte située au-dessus de la barre de navigation et centrée,
/// indiquant l'avancée globale des uploads.
struct UploadProgressPill: View {
    let manager: UploadManager
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            HStack(spacing: 8) {
                if manager.activeTasksCount > 0 {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.accentColor)

                    Text(titleText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)

                    let percent = Int(manager.overallProgress * 100)
                    Text("\(percent)%")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(Motion.animation(.snappy(duration: 0.2)), value: percent)
                        .foregroundStyle(.secondary)
                } else if manager.hasFailures {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)

                    Text("Erreur de transfert")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)

                    Text("Import terminé")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                }

                Image(systemName: "chevron.up")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .floatingChrome(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Suivi des imports")
        .accessibilityValue(manager.activeTasksCount > 0 ? "\(Int(manager.overallProgress * 100)) pour cent" : (manager.hasFailures ? "Erreur de transfert" : "Import terminé"))
        .sensoryFeedback(.success, trigger: manager.activeTasksCount == 0 && !manager.hasFailures)
    }

    private var titleText: String {
        let count = manager.activeTasksCount
        if count == 1 {
            return "1 import en cours"
        } else {
            return "\(count) imports en cours"
        }
    }
}

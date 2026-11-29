import SwiftUI

/// Pastille flottante Liquid Glass résumant la file d'envois en cours.
struct UploadProgressPill: View {
    let manager: UploadManager
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var activeCount: Int { manager.activeTasksCount }

    private var statusTitle: String {
        if activeCount > 0 {
            return activeCount == 1 ? "1 import en cours" : "\(activeCount) imports en cours"
        }
        if manager.hasFailures {
            return "Import interrompu"
        }
        return "Imports terminés"
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                progressIndicator
                VStack(alignment: .leading, spacing: 1) {
                    Text(statusTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                    if activeCount > 0 {
                        Text("\(Int((manager.overallProgress * 100).rounded())) %")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                            .contentTransition(.numericText())
                    }
                }
                Image(systemName: "chevron.up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrvianTheme.inkSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .orvianGlass(in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .orvianHaptic(.impact(weight: .light), trigger: activeCount)
        .accessibilityLabel(statusTitle)
        .accessibilityHint("Ouvre le détail des transferts")
    }

    @ViewBuilder
    private var progressIndicator: some View {
        if activeCount > 0 {
            ZStack {
                Circle()
                    .stroke(OrvianTheme.hairline, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: max(0.06, manager.overallProgress))
                    .stroke(OrvianTheme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : Motion.smooth, value: manager.overallProgress)
            }
            .frame(width: 22, height: 22)
        } else if manager.hasFailures {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.body)
                .foregroundStyle(.orange)
                .frame(width: 22, height: 22)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .font(.body)
                .foregroundStyle(.green)
                .frame(width: 22, height: 22)
        }
    }
}

import SwiftUI

/// En-tête éditorial iPadOS 26 affiché en haut de la barre latérale adaptative.
struct PadSidebarHeader: View {
    let drive: Drive

    private var usedRatio: Double? {
        guard let total = drive.size, total > 0, let used = drive.usedSize else { return nil }
        return min(max(Double(used) / Double(total), 0), 1)
    }

    private var ringTint: Color {
        guard let usedRatio else { return OrvianTheme.accent }
        if usedRatio >= 0.90 { return .red }
        if usedRatio >= 0.78 { return .orange }
        return OrvianTheme.accent
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(OrvianTheme.recessedSurface, lineWidth: 3.5)
                if let usedRatio {
                    Circle()
                        .trim(from: 0, to: max(0.05, usedRatio))
                        .stroke(
                            AngularGradient(
                                colors: [ringTint.opacity(0.7), ringTint],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ringTint)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(drive.name)
                    .font(.headline)
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .lineLimit(1)
                if let used = drive.usedSize, let total = drive.size {
                    Text("\(ByteFormatter.format(used)) / \(ByteFormatter.format(total))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(OrvianTheme.inkSecondary)
                        .lineLimit(1)
                } else {
                    Text("kDrive connecté")
                        .font(.caption)
                        .foregroundStyle(OrvianTheme.inkSecondary)
                }
            }

            Spacer(minLength: 4)

            if let usedRatio {
                Text("\(Int((usedRatio * 100).rounded()))%")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(ringTint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(ringTint.opacity(0.14), in: Capsule())
            }
        }
        .padding(.vertical, 8)
    }
}

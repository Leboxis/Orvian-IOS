import SwiftUI

/// En-tête compact affiché en haut de la barre latérale adaptative sur iPad.
struct PadSidebarHeader: View {
    let drive: Drive

    private var usedRatio: Double? {
        guard let total = drive.size, total > 0, let used = drive.usedSize else { return nil }
        return min(max(Double(used) / Double(total), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(OrvianTheme.accent.opacity(0.14))
                        .frame(width: 36, height: 36)
                    Image(systemName: "externaldrive.fill.badge.icloud")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OrvianTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.name)
                        .font(.headline)
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                    if let used = drive.usedSize, let total = drive.size {
                        Text("\(ByteFormatter.format(used)) sur \(ByteFormatter.format(total))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                            .lineLimit(1)
                    } else {
                        Text("kDrive connecté")
                            .font(.caption)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                }
            }

            if let ratio = usedRatio {
                ProgressView(value: ratio)
                    .tint(ratio > 0.88 ? .orange : OrvianTheme.accent)
            }
        }
        .padding(.vertical, 6)
    }
}

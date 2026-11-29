import SwiftUI

struct ProfileDriveStorageCard: View {
    let drive: Drive
    var itemCount: DirectoryCount? = nil

    private var usedBytes: Int { max(0, drive.usedSize ?? 0) }
    private var totalBytes: Int { max(0, drive.size ?? 0) }

    private var ratio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(usedBytes) / Double(totalBytes), 0), 1)
    }

    private var barTint: Color {
        if ratio >= 0.92 { return .red }
        if ratio >= 0.80 { return .orange }
        return OrvianTheme.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(drive.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                    if totalBytes > 0 {
                        Text("\(ByteFormatter.format(usedBytes)) utilisés sur \(ByteFormatter.format(totalBytes))")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    } else {
                        Text("Stockage kDrive")
                            .font(.subheadline)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                }
                Spacer()
                if totalBytes > 0 {
                    Text("\(Int((ratio * 100).rounded())) %")
                        .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(barTint)
                }
            }

            if totalBytes > 0 {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(OrvianTheme.recessedSurface)
                        Capsule()
                            .fill(barTint)
                            .frame(width: max(8, proxy.size.width * ratio))
                    }
                }
                .frame(height: 10)
                .accessibilityLabel("Espace utilisé : \(Int((ratio * 100).rounded())) pour cent")
            }

            if let itemCount {
                HStack(spacing: OrvianSpacing.lg) {
                    statItem(value: itemCount.files, label: "Fichiers")
                    statItem(value: itemCount.directories, label: "Dossiers")
                    statItem(value: itemCount.count, label: "Total")
                }
                .padding(.top, 2)
            }
        }
        .padding(OrvianSpacing.md)
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private func statItem(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(.headline, design: .rounded, weight: .semibold).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
            Text(label)
                .font(.caption)
                .foregroundStyle(OrvianTheme.inkSecondary)
        }
    }
}

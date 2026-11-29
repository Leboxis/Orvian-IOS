import SwiftUI

struct ProfileDriveStorageCard: View {
    let drive: Drive
    var itemCount: DirectoryCount? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedRatio: Double = 0

    private var usedBytes: Int { max(0, drive.usedSize ?? 0) }
    private var totalBytes: Int { max(0, drive.size ?? 0) }
    private var freeBytes: Int { max(0, totalBytes - usedBytes) }

    private var ratio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(usedBytes) / Double(totalBytes), 0), 1)
    }

    private var ringColors: [Color] {
        if ratio >= 0.92 { return [.orange, .red] }
        if ratio >= 0.80 { return [OrvianTheme.favorite, .orange] }
        return [OrvianTheme.accent, OrvianTheme.accentCyan]
    }

    private var primaryTint: Color {
        if ratio >= 0.92 { return .red }
        if ratio >= 0.80 { return .orange }
        return OrvianTheme.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.md) {
            HStack(spacing: OrvianSpacing.md) {
                if totalBytes > 0 {
                    storageRing
                } else {
                    OrvianIconBadge(systemImage: "externaldrive.fill", tint: OrvianTheme.accent, size: 60)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(drive.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(2)

                    if totalBytes > 0 {
                        Text("\(ByteFormatter.format(usedBytes)) utilisés")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkPrimary)

                        Text("\(ByteFormatter.format(freeBytes)) disponibles sur \(ByteFormatter.format(totalBytes))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Espace kDrive connecté")
                            .font(.subheadline)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                }
                Spacer(minLength: 0)
            }

            if let itemCount {
                HStack(spacing: OrvianSpacing.xs) {
                    StorageStatTile(value: itemCount.files, label: "Fichiers", symbol: "doc.fill", tint: OrvianTheme.accent)
                    StorageStatTile(value: itemCount.directories, label: "Dossiers", symbol: "folder.fill", tint: OrvianTheme.accentCyan)
                    StorageStatTile(value: itemCount.count, label: "Total", symbol: "square.stack.3d.up.fill", tint: .green)
                }
            }
        }
        .padding(OrvianSpacing.md)
        .orvianCard(cornerRadius: OrvianRadius.panel, elevated: true)
        .onAppear {
            if reduceMotion {
                animatedRatio = ratio
            } else {
                withAnimation(.spring(duration: 0.9, bounce: 0.12)) {
                    animatedRatio = ratio
                }
            }
        }
        .onChange(of: ratio) { _, next in
            if reduceMotion {
                animatedRatio = next
            } else {
                withAnimation(Motion.smooth) {
                    animatedRatio = next
                }
            }
        }
    }

    private var storageRing: some View {
        ZStack {
            Circle()
                .stroke(OrvianTheme.recessedSurface, lineWidth: 11)

            Circle()
                .trim(from: 0, to: max(0.03, animatedRatio))
                .stroke(
                    AngularGradient(
                        colors: ringColors + [ringColors.first ?? OrvianTheme.accent],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: primaryTint.opacity(0.28), radius: 6)

            VStack(spacing: 0) {
                Text("\(Int((ratio * 100).rounded()))")
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .contentTransition(.numericText())
                Text("%")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(OrvianTheme.inkSecondary)
            }
        }
        .frame(width: 96, height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Espace utilisé : \(Int((ratio * 100).rounded())) pour cent")
    }
}

private struct StorageStatTile: View {
    let value: Int
    let label: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(OrvianTheme.inkSecondary)
            }
            Text("\(value)")
                .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(OrvianTheme.recessedSurface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

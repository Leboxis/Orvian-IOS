import SwiftUI

/// Le quota du drive, avec une jauge courte et deux valeurs lisibles.
struct ProfileDriveStorageCard: View {
    let session: SessionStore
    let drive: Drive
    var refreshFailed = false
    @Environment(\.interfaceStyle) private var interfaceStyle

    var body: some View {
        let used = drive.usedSize.flatMap { $0 >= 0 ? $0 : nil }
        let total = drive.size.flatMap { $0 > 0 ? $0 : nil }
        let free = total.flatMap { total in used.map { max(total - $0, 0) } }
        let ratio: Double? = used.flatMap { u in total.map { t in min(Double(u) / Double(t), 1) } }

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if interfaceStyle.isCloud {
                    Image(systemName: "externaldrive.badge.icloud")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CloudPalette.accent)
                        .frame(width: 38, height: 38)
                        .background(CloudPalette.accentSoft, in: Circle())
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "externaldrive.badge.icloud")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if interfaceStyle.isCloud, let ratio {
                        Text("\(Int((ratio * 100).rounded())) % utilisé")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if session.drives.count > 1 {
                    Menu {
                        ForEach(session.drives) { candidate in
                            Button {
                                session.selectDrive(candidate)
                            } label: {
                                if candidate.id == drive.id {
                                    Label(candidate.name, systemImage: "checkmark")
                                } else {
                                    Text(candidate.name)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Changer de drive")
                }
            }

            if let ratio {
                if interfaceStyle.isCloud {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(CloudPalette.tray)
                                .frame(height: 8)
                            Capsule()
                                .fill(ratio >= 0.9 ? DS.Status.warningInk : CloudPalette.accent)
                                .frame(width: max(8, proxy.size.width * ratio), height: 8)
                                .animation(Motion.animation(.spring(response: 0.45, dampingFraction: 0.85)), value: ratio)
                        }
                    }
                    .frame(height: 8)
                    .accessibilityLabel("Stockage utilisé")
                    .accessibilityValue("\(Int((ratio * 100).rounded())) pour cent")
                } else {
                    ProgressView(value: ratio)
                        .tint(ratio >= 0.9 ? .orange : .accentColor)
                        .accessibilityLabel("Stockage utilisé")
                }
            }

            HStack(alignment: .firstTextBaseline) {
                storageValue(used, label: "utilisés", tint: CloudPalette.accentColor(for: interfaceStyle))
                Spacer(minLength: 12)
                storageValue(free, label: "libres", tint: .secondary)
            }
            .font(.caption)
            .monospacedDigit()

            if refreshFailed {
                Text("Dernière mesure connue · actualisation indisponible")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func storageValue(_ bytes: Int?, label: String, tint: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(ByteFormatter.string(fromBytes: bytes)).fontWeight(.semibold).foregroundStyle(tint)
                Text(label).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(ByteFormatter.string(fromBytes: bytes)).fontWeight(.semibold).foregroundStyle(tint)
                Text(label).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

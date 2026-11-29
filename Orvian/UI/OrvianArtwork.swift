import SwiftUI

// MARK: - Sculpted Cupertino Vector Folder Artwork

/// Icône de dossier multicouche dessinée en vectoriel pur (onglet arrière, feuille
/// intérieure et rabat sculpté avec reflet spéculaire), teintée selon la couleur kDrive.
struct BespokeFolderArtwork: View {
    let tint: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let w = size * 0.72
            let h = size * 0.56

            ZStack {
                // Back folder tab silhouette
                FolderBackShape()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.95), tint.opacity(0.74)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: w, height: h)

                // Crisp inner document sheet peeking above the front flap
                RoundedRectangle(cornerRadius: max(3, size * 0.04), style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.84) : Color.white)
                    .frame(width: w * 0.84, height: h * 0.56)
                    .offset(y: -h * 0.14)
                    .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)

                // Sculpted front folder body with subtle specular rim
                RoundedRectangle(cornerRadius: max(5, size * 0.08), style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.88), tint],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: max(5, size * 0.08), style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.55), Color.white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .frame(width: w, height: h * 0.76)
                    .offset(y: h * 0.12)
                    .shadow(color: tint.opacity(colorScheme == .dark ? 0.35 : 0.24), radius: 8, y: 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

private struct FolderBackShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) * 0.14
        let tabWidth = rect.width * 0.42
        let tabHeight = rect.height * 0.18

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + tabWidth - r, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + tabWidth + tabHeight * 0.55, y: rect.minY + tabHeight),
            control: CGPoint(x: rect.minX + tabWidth, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY + tabHeight))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + tabHeight + r),
            control: CGPoint(x: rect.maxX, y: rect.minY + tabHeight)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Sculpted Non-Thumbnail File Poster Artwork

/// Affiche éditoriale pour les documents sans miniature (PDF, audio, code, archive, tableur).
struct BespokeFileArtwork: View {
    let kind: FileKind
    let fileExtension: String?
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var badgeLabel: String? {
        guard let ext = fileExtension?.trimmingCharacters(in: .whitespacesAndNewlines), !ext.isEmpty else {
            return nil
        }
        return String(ext.prefix(5)).uppercased()
    }

    var body: some View {
        ZStack {
            // Soft architectural surface + subtle diagonal pigment wash
            LinearGradient(
                colors: colorScheme == .dark
                    ? [kind.tint.opacity(0.24), OrvianTheme.recessedSurface]
                    : [kind.tint.opacity(0.14), Color.white],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Decorative subtle corner tint highlight
            Circle()
                .fill(kind.tint.opacity(colorScheme == .dark ? 0.22 : 0.14))
                .frame(width: compact ? 44 : 88, height: compact ? 44 : 88)
                .blur(radius: compact ? 10 : 18)
                .offset(x: compact ? -10 : -22, y: compact ? -10 : -22)

            if compact {
                Image(systemName: kind.symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(kind.tint)
            } else {
                VStack(alignment: .leading) {
                    HStack {
                        OrvianIconBadge(systemImage: kind.symbolName, tint: kind.tint, size: 36)
                        Spacer()
                    }
                    Spacer(minLength: 4)
                    HStack {
                        if let badgeLabel {
                            Text(badgeLabel)
                                .font(.caption2.weight(.bold).monospaced())
                                .foregroundStyle(colorScheme == .dark ? .white : kind.tint)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    kind.tint.opacity(colorScheme == .dark ? 0.34 : 0.14),
                                    in: Capsule()
                                )
                        } else {
                            Text(kind.label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(OrvianTheme.inkSecondary)
                        }
                        Spacer()
                    }
                }
                .padding(12)
            }
        }
        .accessibilityHidden(true)
    }
}

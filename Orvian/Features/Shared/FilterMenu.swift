import SwiftUI

/// Bouton et feuille/popover de tri et filtrage des fichiers.
struct FilterMenu: View {
    @Binding var filters: FileFilters
    var allowsDirectoryToggle: Bool = true
    var supportsDurationAndOrientation: Bool = true

    @State private var isPresented = false
    @Environment(\.iPadLayout) private var iPadLayout
    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    var body: some View {
        Button {
            isPresented = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: filters.isActive
                      ? "line.3.horizontal.decrease.circle.fill"
                      : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(filters.isActive ? OrvianTheme.accent : .primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())

                if filters.isActive {
                    Circle()
                        .fill(OrvianTheme.accent)
                        .frame(width: 7, height: 7)
                        .offset(x: -8, y: 9)
                }
            }
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .sensoryFeedback(.selection, trigger: isPresented) { _, _ in hapticsEnabled }
        .accessibilityLabel(filters.isActive ? "Filtres actifs" : "Trier et filtrer")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            FilterOptionsSheet(
                filters: $filters,
                allowsDirectoryToggle: allowsDirectoryToggle,
                supportsDurationAndOrientation: supportsDurationAndOrientation
            )
            .frame(minWidth: iPadLayout.isPad ? 340 : nil)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

private struct FilterOptionsSheet: View {
    @Binding var filters: FileFilters
    let allowsDirectoryToggle: Bool
    let supportsDurationAndOrientation: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Type de contenu") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(FileFilters.MediaFilter.allCases) { media in
                            let selected = filters.media == media
                            Button {
                                filters.media = media
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: media.symbol(selected: selected))
                                        .font(.system(size: 18, weight: .semibold))
                                    Text(media.title)
                                        .font(.caption.weight(selected ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(selected ? OrvianTheme.accent : OrvianTheme.inkPrimary)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(
                                    selected ? OrvianTheme.accent.opacity(0.14) : OrvianTheme.recessedSurface,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(selected ? OrvianTheme.accent.opacity(0.5) : .clear, lineWidth: 1)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    if allowsDirectoryToggle {
                        Toggle("Masquer les dossiers", isOn: $filters.filesOnly)
                    }
                }

                if supportsDurationAndOrientation {
                    Section("Vidéos") {
                        HStack(spacing: 8) {
                            ForEach(FileFilters.Orientation.allCases) { orientation in
                                let selected = filters.orientation == orientation
                                Button {
                                    filters.orientation = selected ? nil : orientation
                                } label: {
                                    Label(orientation.title, systemImage: orientation.symbol(selected: selected))
                                        .font(.caption.weight(selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? OrvianTheme.accent : OrvianTheme.inkPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(
                                            selected ? OrvianTheme.accent.opacity(0.14) : OrvianTheme.recessedSurface,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        )
                                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)

                        Toggle("Vidéos 4K uniquement", isOn: $filters.highResolutionVideosOnly)
                    }
                }

                Section("Tri") {
                    Picker("Trier par", selection: $filters.sort) {
                        ForEach(FileFilters.SortMode.allCases) { mode in
                            if supportsDurationAndOrientation || mode != .duration {
                                Label(mode.title, systemImage: mode.symbol).tag(mode)
                            }
                        }
                    }

                    if filters.sort != .original {
                        Picker("Ordre", selection: $filters.direction) {
                            ForEach(FileFilters.Direction.allCases) { dir in
                                Label(dir.title, systemImage: dir.symbol).tag(dir)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if filters.isActive {
                    Section {
                        Button("Réinitialiser les filtres", role: .destructive) {
                            filters = FileFilters()
                        }
                    }
                }
            }
            .navigationTitle("Trier et filtrer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

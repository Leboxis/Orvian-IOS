import SwiftUI
import UniformTypeIdentifiers

struct ImportEligibility: Equatable, Sendable {
    var isAllowed = false
    var driveId: Int? = nil

    func callAsFunction(_ targetDriveId: Int) -> Bool {
        isAllowed && driveId == targetDriveId
    }
}

extension EnvironmentValues {
    @Entry var canImportFiles = ImportEligibility()
}

/// Provider URLs expire at the end of their callback; stage before switching actors.
struct FileDropTarget: ViewModifier {
    var isEnabled: Bool
    let onFiles: ([URL]) -> Void
    let onError: (String) -> Void
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted && isEnabled {
                    ZStack {
                        RoundedRectangle(cornerRadius: OrvianRadius.panel, style: .continuous)
                            .fill(OrvianTheme.accent.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: OrvianRadius.panel, style: .continuous)
                                    .strokeBorder(OrvianTheme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                            )
                            .padding(8)

                        Label("Déposer pour importer", systemImage: "arrow.down.doc.fill")
                            .font(.headline)
                            .foregroundStyle(OrvianTheme.inkPrimary)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .orvianGlass(in: Capsule(), interactive: false)
                    }
                    .allowsHitTesting(false)
                    .transition(Motion.animation(Motion.smooth) != nil ? .opacity : .identity)
                }
            }
            .onDrop(of: [UTType.item], isTargeted: $isTargeted) { providers in
                guard isEnabled, !providers.isEmpty else { return false }
                guard providers.count <= 20 else {
                    onError("Importez au maximum 20 fichiers à la fois.")
                    return false
                }
                for provider in providers {
                    provider.loadFileRepresentation(forTypeIdentifier: UTType.item.identifier) { url, error in
                        let result: Result<URL, Error>
                        do {
                            guard let url else { throw error ?? DroppedFileStaging.ImportError.regularFileRequired }
                            result = .success(try DroppedFileStaging.copy(url))
                        } catch { result = .failure(error) }
                        Task { @MainActor in
                            switch result {
                            case .success(let url): onFiles([url])
                            case .failure(let error): onError("Import impossible : \(error.localizedDescription)")
                            }
                        }
                    }
                }
                return true
            }
    }
}

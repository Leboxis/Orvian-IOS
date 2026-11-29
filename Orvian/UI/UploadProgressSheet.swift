import SwiftUI

/// Feuille modale listant l'ensemble des imports en cours, réussis ou échoués.
struct UploadProgressSheet: View {
    let manager: UploadManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if manager.tasks.isEmpty {
                    ContentUnavailableView(
                        "Aucun transfert",
                        systemImage: "arrow.up.circle",
                        description: Text("Les fichiers que vous importez apparaissent ici.")
                    )
                } else {
                    List {
                        if manager.activeTasksCount > 0 {
                            Section("Progression globale") {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("\(manager.activeTasksCount) fichier(s) restant(s)")
                                            .font(.subheadline.weight(.medium))
                                        Spacer()
                                        Text("\(Int((manager.overallProgress * 100).rounded())) %")
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(OrvianTheme.inkSecondary)
                                    }
                                    ProgressView(value: manager.overallProgress)
                                        .tint(OrvianTheme.accent)
                                }
                                .padding(.vertical, 4)
                            }
                        }

                        Section("Fichiers") {
                            ForEach(manager.tasks) { task in
                                UploadTaskRow(task: task, canRetry: manager.canRetry(taskId: task.id)) {
                                    manager.retryUpload(taskId: task.id)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Imports")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if manager.completedTasksCount > 0 || manager.hasFailures {
                        Button("Effacer") {
                            manager.clearCompleted()
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if manager.activeTasksCount > 0 {
                        Button("Tout annuler", role: .destructive) {
                            manager.cancelAllAndClear()
                        }
                    }
                    Button("Fermer") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct UploadTaskRow: View {
    let task: UploadTaskItem
    let canRetry: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                statusIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.fileName)
                        .font(.body)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(subtitleColor)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                if case .failed = task.status, canRetry {
                    Button("Réessayer", action: onRetry)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(minHeight: 36)
                }
            }
            if case .inProgress(let progress) = task.status {
                ProgressView(value: progress)
                    .tint(OrvianTheme.accent)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch task.status {
        case .queued:
            Image(systemName: "clock")
                .foregroundStyle(OrvianTheme.inkSecondary)
        case .inProgress:
            ProgressView()
                .controlSize(.small)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
        }
    }

    private var subtitle: String {
        let size = ByteFormatter.format(task.totalBytes)
        switch task.status {
        case .queued:
            return "En attente (\(size))"
        case .inProgress(let progress):
            return "\(Int((progress * 100).rounded())) % sur \(size)"
        case .completed:
            return "Importé (\(size))"
        case .failed(let message):
            return message
        }
    }

    private var subtitleColor: Color {
        if case .failed = task.status { return .red }
        return OrvianTheme.inkSecondary
    }
}

import QuickLook
import SwiftUI

struct DocumentPreviewView: View {
    let driveId: Int
    let file: DriveFile

    @Environment(\.dismiss) private var dismiss
    @State private var lifetime = DocumentPreviewLifetime()

    var body: some View {
        NavigationStack {
            Group {
                if let copy = lifetime.copy {
                    QuickLookPreviewController(copy: copy)
                        .ignoresSafeArea(edges: .bottom)
                } else if let error = lifetime.errorMessage {
                    ContentUnavailableView {
                        Label("Aperçu indisponible", systemImage: "doc.badge.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Réessayer") {
                            Task { await loadPreview() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    VStack(spacing: OrvianSpacing.sm) {
                        ProgressView()
                        Text("Préparation de l'aperçu…")
                            .font(.subheadline)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(OrvianTheme.canvas)
            .navigationTitle(file.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await FileDownloadService.shared.downloadAndShare(driveId: driveId, file: file) }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Partager")
                }
            }
        }
        .task(id: "\(driveId)-\(file.id)") {
            await loadPreview()
        }
        .onDisappear {
            lifetime.cancelLoading()
        }
    }

    private func loadPreview() async {
        await lifetime.load {
            guard let url = await MediaURLCache.shared.url(driveId: driveId, fileId: file.id) else {
                throw APIError.invalidURL
            }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.urlCredentialStorage = nil
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            let (tempURL, response) = try await session.download(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                try? FileManager.default.removeItem(at: tempURL)
                throw APIError.invalidResponse
            }
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("OrvianPreview", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
            let safeName = (file.name as NSString).lastPathComponent
            let destination = directory.appendingPathComponent(safeName.isEmpty ? "document" : safeName)
            try FileManager.default.moveItem(at: tempURL, to: destination)
            return DocumentPreviewCopy(url: destination)
        }
    }
}

private struct QuickLookPreviewController: UIViewControllerRepresentable {
    let copy: DocumentPreviewCopy

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        context.coordinator.copy = copy
        uiViewController.reloadData()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(copy: copy)
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var copy: DocumentPreviewCopy

        init(copy: DocumentPreviewCopy) {
            self.copy = copy
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            copy.url as NSURL
        }
    }
}

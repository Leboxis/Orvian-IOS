import SwiftUI

/// Sélecteur de dossier de destination pour déplacer des fichiers/dossiers.
struct MoveDestinationPicker: View {
    let driveId: Int
    let files: [DriveFile]
    let initialDirectory: DriveFile?
    let onConfirm: (DriveFile) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: MoveDestinationModel
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""

    private var excludedIds: Set<Int> {
        Set(files.filter(\.isDirectory).map(\.id))
    }

    init(
        driveId: Int,
        files: [DriveFile],
        initialDirectory: DriveFile?,
        onConfirm: @escaping (DriveFile) -> Void
    ) {
        self.driveId = driveId
        self.files = files
        self.initialDirectory = initialDirectory
        self.onConfirm = onConfirm
        self._model = State(initialValue: MoveDestinationModel(
            driveId: driveId,
            files: files,
            initialDirectory: initialDirectory
        ))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let directory = model.directory {
                    MoveDirectoryList(
                        driveId: driveId,
                        directory: directory,
                        excludedIds: excludedIds,
                        reloadRevision: model.reloadRevision,
                        onOpenFolder: { model.open($0) }
                    )
                } else if model.isBusy {
                    ProgressView("Chargement du dossier…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        "Destination indisponible",
                        systemImage: "folder.badge.questionmark",
                        description: Text(model.error ?? "Impossible de déterminer le dossier parent.")
                    )
                }
            }
            .navigationTitle(model.directory?.name ?? "Déplacer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if model.canGoUp {
                        Button {
                            Task { await model.goUp() }
                        } label: {
                            Label("Dossier parent", systemImage: "arrow.up.to.line")
                        }
                        .disabled(model.isBusy)
                    }
                    Button {
                        newFolderName = ""
                        showNewFolderAlert = true
                    } label: {
                        Label("Nouveau dossier", systemImage: "folder.badge.plus")
                    }
                    .disabled(model.directory == nil || model.isBusy)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomActionBar
            }
            .task {
                await model.loadStart()
            }
            .alert("Nouveau dossier", isPresented: $showNewFolderAlert) {
                TextField("Nom du dossier", text: $newFolderName)
                    .autocorrectionDisabled()
                Button("Annuler", role: .cancel) {}
                Button("Créer") {
                    Task { await model.createFolder(name: newFolderName) }
                }
            }
            .alert(
                "Déplacement impossible",
                isPresented: Binding(
                    get: { model.error != nil },
                    set: { if !$0 { model.error = nil } }
                )
            ) {
                Button("OK", role: .cancel) { model.error = nil }
            } message: {
                Text(model.error ?? "")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var bottomActionBar: some View {
        VStack(spacing: 8) {
            Divider().overlay(OrvianTheme.hairline)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(files.count == 1 ? "Déplacer 1 élément" : "Déplacer \(files.count) éléments")
                        .font(.caption)
                        .foregroundStyle(OrvianTheme.inkSecondary)
                    Text(model.directory?.name ?? "Sélectionnez un dossier")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    Task {
                        if let destination = await model.confirmedDestination() {
                            onConfirm(destination)
                            dismiss()
                        }
                    }
                } label: {
                    if model.isBusy {
                        ProgressView()
                            .frame(minWidth: 88, minHeight: 36)
                    } else {
                        Text("Déplacer ici")
                            .fontWeight(.semibold)
                            .frame(minHeight: 36)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.directory == nil || model.isBusy)
            }
            .padding(.horizontal, OrvianSpacing.md)
            .padding(.bottom, OrvianSpacing.sm)
        }
        .background(OrvianTheme.elevatedSurface)
    }
}

private struct MoveDirectoryList: View {
    let driveId: Int
    let directory: DriveFile
    let excludedIds: Set<Int>
    let reloadRevision: Int
    let onOpenFolder: (DriveFile) -> Void

    @State private var viewModel: FileGridViewModel

    init(
        driveId: Int,
        directory: DriveFile,
        excludedIds: Set<Int>,
        reloadRevision: Int,
        onOpenFolder: @escaping (DriveFile) -> Void
    ) {
        self.driveId = driveId
        self.directory = directory
        self.excludedIds = excludedIds
        self.reloadRevision = reloadRevision
        self.onOpenFolder = onOpenFolder
        self._viewModel = State(initialValue: FileGridViewModel(source: .directory(directory.id), driveId: driveId))
    }

    private var subfolders: [DriveFile] {
        viewModel.items.filter { $0.isDirectory && !excludedIds.contains($0.id) }
    }

    var body: some View {
        List {
            if viewModel.isInitialLoading && viewModel.items.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .listRowBackground(Color.clear)
            } else if subfolders.isEmpty {
                ContentUnavailableView(
                    "Aucun sous-dossier",
                    systemImage: "folder",
                    description: Text("Appuyez sur « Déplacer ici » pour placer les éléments dans ce dossier.")
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(subfolders) { folder in
                    Button {
                        onOpenFolder(folder)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "folder.fill")
                                .font(.title3)
                                .foregroundStyle(Color(hex: folder.color) ?? FileKind.folder.tint)
                            Text(folder.name)
                                .font(.body)
                                .foregroundStyle(OrvianTheme.inkPrimary)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(OrvianTheme.inkTertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if folder.id == subfolders.last?.id, viewModel.hasMore {
                            Task { await viewModel.loadMoreIfNeeded() }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .task(id: "\(directory.id)-\(reloadRevision)") {
            if viewModel.source != .directory(directory.id) {
                viewModel = FileGridViewModel(source: .directory(directory.id), driveId: driveId)
            }
            await viewModel.reload(forceNetwork: reloadRevision > 0)
        }
    }
}

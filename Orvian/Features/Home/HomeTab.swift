import SwiftUI

struct HomeTab: View {
    let drive: Drive
    let router: ViewerRouter
    @Bindable var navState: TabNavigationState

    @State private var startDirectory: DriveFile

    init(drive: Drive, router: ViewerRouter, navState: TabNavigationState) {
        self.drive = drive
        self.router = router
        self.navState = navState
        self._startDirectory = State(initialValue: Self.resolveStartDirectory(drive: drive))
    }

    var body: some View {
        NavigationStack(path: $navState.homePath) {
            DirectoryView(
                drive: drive,
                directory: startDirectory,
                breadcrumb: [startDirectory],
                router: router,
                onOpenDirectory: { folder in
                    Motion.withoutNavigationAnimation {
                        navState.homePath.append(folder)
                    }
                },
                onNavigateToAncestor: { _ in
                    Motion.withoutNavigationAnimation {
                        navState.homePath = []
                    }
                }
            )
            .navigationDestination(for: DriveFile.self) { folder in
                let trail = [startDirectory] + upTo(folder, in: navState.homePath)
                DirectoryView(
                    drive: drive,
                    directory: folder,
                    breadcrumb: trail,
                    router: router,
                    onOpenDirectory: { subfolder in
                        Motion.withoutNavigationAnimation {
                            navState.homePath.append(subfolder)
                        }
                    },
                    onNavigateToAncestor: { target in
                        Motion.withoutNavigationAnimation {
                            if target.id == startDirectory.id {
                                navState.homePath = []
                            } else if let idx = navState.homePath.firstIndex(where: { $0.id == target.id }) {
                                navState.homePath = Array(navState.homePath.prefix(idx + 1))
                            }
                        }
                    }
                )
            }
        }
        .environment(\.fileBrowserScope, .home)
    }

    private func upTo(_ folder: DriveFile, in path: [DriveFile]) -> [DriveFile] {
        guard let index = path.firstIndex(where: { $0.id == folder.id }) else {
            return [folder]
        }
        return Array(path.prefix(index + 1))
    }

    private static func resolveStartDirectory(drive: Drive) -> DriveFile {
        let key = "home_start_dir_locked_\(drive.id)"
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode(DriveFile.self, from: data) {
            return decoded
        }
        return .root(name: drive.name)
    }
}

import SwiftUI

struct AnimatedGIFView: View {
    let driveId: Int
    let fileId: Int
    var onTap: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gif: GIFImage?
    @State private var displayedFrame: CGImage?
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        ZStack {
            if let displayedFrame {
                Image(decorative: displayedFrame, scale: 1.0)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap?() }
            } else if isLoading {
                ProgressView()
                    .tint(.white)
            } else if failed {
                ContentUnavailableView(
                    "GIF indisponible",
                    systemImage: "photo.badge.exclamationmark",
                    description: Text("Impossible de décoder cette image animée.")
                )
                .foregroundStyle(.white)
            }
        }
        .task(id: "\(driveId)-\(fileId)") {
            isLoading = true
            failed = false
            guard let loaded = await GIFImageStore.shared.image(driveId: driveId, fileId: fileId) else {
                isLoading = false
                failed = true
                return
            }
            gif = loaded
            displayedFrame = loaded.firstFrame.image
            isLoading = false

            guard loaded.frameCount > 1, !reduceMotion else { return }
            var index = 1
            var delay = loaded.firstFrame.delay
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { break }
                if let next = await loaded.source.frame(at: index) {
                    displayedFrame = next.image
                    delay = next.delay
                }
                index = (index + 1) % loaded.frameCount
            }
        }
    }
}

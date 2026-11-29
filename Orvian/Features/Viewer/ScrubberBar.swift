import SwiftUI

/// Barre de défilement vidéo tactile (cible verticale >= 44 pt, piste fine au repos).
struct ScrubberBar: View {
    let currentTime: Double
    let duration: Double
    var bufferedTime: Double = 0
    let onScrubChanged: (Double, Bool) -> Void
    let onScrubEnded: (Double) -> Void

    @State private var isDragging = false
    @State private var dragProgress: Double = 0
    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var safeDuration: Double {
        duration.isFinite && duration > 0 ? duration : 0
    }

    private var activeProgress: Double {
        if isDragging { return dragProgress }
        guard safeDuration > 0 else { return 0 }
        return min(max(currentTime / safeDuration, 0), 1)
    }

    private var bufferedProgress: Double {
        guard safeDuration > 0 else { return 0 }
        return min(max(bufferedTime / safeDuration, 0), 1)
    }

    private var displayedTime: Double {
        isDragging ? dragProgress * safeDuration : max(0, currentTime)
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let trackHeight: CGFloat = isDragging ? 9 : 5
                let knobDiameter: CGFloat = isDragging ? 18 : 12

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.24))
                        .frame(height: trackHeight)

                    if bufferedProgress > activeProgress {
                        Capsule()
                            .fill(Color.white.opacity(0.36))
                            .frame(width: width * bufferedProgress, height: trackHeight)
                    }

                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(trackHeight, width * activeProgress), height: trackHeight)

                    Circle()
                        .fill(Color.white)
                        .frame(width: knobDiameter, height: knobDiameter)
                        .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
                        .offset(x: min(max(0, width * activeProgress - knobDiameter / 2), width - knobDiameter))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard safeDuration > 0 else { return }
                            let progress = min(max(Double(value.location.x / width), 0), 1)
                            let wasDragging = isDragging
                            if !wasDragging {
                                isDragging = true
                            }
                            dragProgress = progress
                            onScrubChanged(progress * safeDuration, !wasDragging)
                        }
                        .onEnded { value in
                            guard safeDuration > 0 else {
                                isDragging = false
                                return
                            }
                            let progress = min(max(Double(value.location.x / width), 0), 1)
                            dragProgress = progress
                            isDragging = false
                            onScrubEnded(progress * safeDuration)
                        }
                )
            }
            .frame(height: 44)
            .animation(reduceMotion ? nil : Motion.snappy, value: isDragging)

            HStack {
                Text(Self.formatTime(displayedTime))
                Spacer()
                Text(safeDuration > 0 ? "-\(Self.formatTime(max(0, safeDuration - displayedTime)))" : "0:00")
            }
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.84))
        }
        .sensoryFeedback(.selection, trigger: isDragging) { _, newValue in
            hapticsEnabled && newValue
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position de lecture")
        .accessibilityValue("\(Self.formatTime(displayedTime)) sur \(Self.formatTime(safeDuration))")
        .accessibilityAdjustableAction { direction in
            guard safeDuration > 0 else { return }
            let step = max(5.0, safeDuration * 0.05)
            let next: Double
            switch direction {
            case .increment: next = min(safeDuration, currentTime + step)
            case .decrement: next = max(0, currentTime - step)
            @unknown default: return
            }
            onScrubEnded(next)
        }
    }

    static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

import SwiftUI

/// Incrustation de sous-titres lisible, calibrée sur les préférences `SubtitleSettings`.
struct SubtitleOverlay: View {
    let text: String?
    var statusText: String? = nil

    @AppStorage(SubtitleSettings.fontSizeKey) private var fontSize = SubtitleSettings.defaultFontSize
    @AppStorage(SubtitleSettings.backgroundOpacityKey) private var backgroundOpacity = SubtitleSettings.defaultBackgroundOpacity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let displayText = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayStatus = statusText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleContent = (displayText?.isEmpty == false) ? displayText : displayStatus
        let isStatus = displayText?.isEmpty != false && displayStatus?.isEmpty == false

        if let visibleContent {
            Text(visibleContent)
                .font(.system(size: SubtitleSettings.fontSize(fontSize), weight: isStatus ? .medium : .semibold))
                .foregroundStyle(isStatus ? Color.white.opacity(0.86) : Color.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(SubtitleSettings.backgroundOpacity(backgroundOpacity)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                )
                .padding(.horizontal, OrvianSpacing.lg)
                .transition(reduceMotion ? .identity : .opacity)
                .accessibilityLabel(visibleContent)
        }
    }
}

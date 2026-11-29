import SwiftUI

struct SubtitleSettingsView: View {
    @AppStorage(SubtitleSettings.modeKey) private var preferredMode = SubtitleMode.french
    @AppStorage(SubtitleSettings.sourceKey) private var sourceLanguage = SubtitleSourceLanguage.english
    @AppStorage(SubtitleSettings.fontSizeKey) private var fontSize = SubtitleSettings.defaultFontSize
    @AppStorage(SubtitleSettings.backgroundOpacityKey) private var backgroundOpacity = SubtitleSettings.defaultBackgroundOpacity
    @AppStorage(SubtitleSettings.displayDurationKey) private var displayDuration = SubtitleSettings.defaultDisplayDuration

    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight

    var body: some View {
        Form {
            Section("Aperçu en conditions réelles") {
                ZStack(alignment: .bottom) {
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.13, blue: 0.22),
                            Color(red: 0.04, green: 0.06, blue: 0.10),
                            Color.black
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            Circle().fill(Color.white.opacity(0.25)).frame(width: 6, height: 6)
                            Text("16:9 · Aperçu lecteur")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.white.opacity(0.55))
                        }
                        .padding(10)
                    }
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))

                    SubtitleOverlay(text: "Exemple de sous-titre traduit en français.")
                        .padding(.bottom, 14)
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
            }

            Section("Langue et mode par défaut") {
                Picker("Mode préféré", selection: $preferredMode) {
                    ForEach(SubtitleMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Picker("Langue parlée", selection: $sourceLanguage) {
                    ForEach(SubtitleSourceLanguage.allCases) { lang in
                        Text(lang.title).tag(lang)
                    }
                }
            }

            Section("Apparence et temporisation") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Taille du texte")
                        Spacer()
                        Text("\(Int(SubtitleSettings.fontSize(fontSize).rounded())) pt")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                    Slider(value: $fontSize, in: 14...28, step: 1)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Opacité du fond")
                        Spacer()
                        Text("\(Int((SubtitleSettings.backgroundOpacity(backgroundOpacity) * 100).rounded())) %")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                    Slider(value: $backgroundOpacity, in: 0.60...0.95, step: 0.05)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Durée d'affichage maximale")
                        Spacer()
                        Text("\(Int(SubtitleSettings.displayDuration(displayDuration).rounded())) s")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                    }
                    Slider(value: $displayDuration, in: 3...10, step: 1)
                }
            }

            Section {
                Button("Rétablir les réglages par défaut") {
                    preferredMode = .french
                    sourceLanguage = .english
                    fontSize = SubtitleSettings.defaultFontSize
                    backgroundOpacity = SubtitleSettings.defaultBackgroundOpacity
                    displayDuration = SubtitleSettings.defaultDisplayDuration
                }
            }
        }
        .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
        .navigationTitle("Sous-titres")
        .navigationBarTitleDisplayMode(.inline)
    }
}

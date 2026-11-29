import SwiftUI

struct SubtitleSettingsView: View {
    @AppStorage(SubtitleSettings.modeKey) private var preferredMode = SubtitleMode.french
    @AppStorage(SubtitleSettings.sourceKey) private var sourceLanguage = SubtitleSourceLanguage.english
    @AppStorage(SubtitleSettings.fontSizeKey) private var fontSize = SubtitleSettings.defaultFontSize
    @AppStorage(SubtitleSettings.backgroundOpacityKey) private var backgroundOpacity = SubtitleSettings.defaultBackgroundOpacity
    @AppStorage(SubtitleSettings.displayDurationKey) private var displayDuration = SubtitleSettings.defaultDisplayDuration

    var body: some View {
        Form {
            Section("Aperçu") {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.14, green: 0.17, blue: 0.24), Color(red: 0.08, green: 0.10, blue: 0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))

                    SubtitleOverlay(text: "Exemple de sous-titre traduit en français.")
                        .padding(.vertical, 8)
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
        .navigationTitle("Sous-titres")
        .navigationBarTitleDisplayMode(.inline)
    }
}

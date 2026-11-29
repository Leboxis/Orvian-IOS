import SwiftUI

struct PerfView: View {
    @ObservedObject private var perf = Perf.shared

    var body: some View {
        List {
            Section("Résumé") {
                LabeledContent("Requêtes totales") {
                    Text("\(perf.totalRequests)").monospacedDigit()
                }
                LabeledContent("Latence moyenne") {
                    Text("\(perf.averageMs) ms").monospacedDigit()
                }
                LabeledContent("Miniatures") {
                    Text("\(perf.thumbnailRequests)").monospacedDigit()
                }
                LabeledContent("Servies depuis le cache") {
                    Text("\(perf.cachedRequests)").monospacedDigit()
                }
            }

            if !perf.statsByEndpoint.isEmpty {
                Section("Par endpoint") {
                    ForEach(perf.statsByEndpoint, id: \.name) { stat in
                        HStack {
                            Text(stat.name)
                                .font(.callout.monospaced())
                                .lineLimit(1)
                            Spacer()
                            Text("\(stat.count)× · moy \(stat.averageMs) ms · max \(stat.maxMs) ms")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(OrvianTheme.inkSecondary)
                        }
                    }
                }
            }

            if !perf.entries.isEmpty {
                Section("Derniers appels") {
                    ForEach(perf.entries.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("\(entry.method) \(entry.path)")
                                    .font(.caption.monospaced())
                                    .lineLimit(1)
                                Spacer()
                                Text("\(entry.status)")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle((200..<300).contains(entry.status) ? Color.green : Color.red)
                            }
                            HStack(spacing: 8) {
                                Text("\(entry.durationMs) ms")
                                Text("·")
                                Text(ByteFormatter.format(entry.bytes))
                                if entry.fromCache {
                                    Text("· Cache")
                                        .foregroundStyle(OrvianTheme.accent)
                                }
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Diagnostic réseau")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Réinitialiser") {
                    perf.reset()
                }
                .disabled(perf.totalRequests == 0)
            }
        }
    }
}

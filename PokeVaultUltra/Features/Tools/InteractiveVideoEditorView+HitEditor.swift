import SwiftUI
import AVFoundation
import PhotosUI
import Photos

extension InteractiveVideoEditorView {
    func formatSignedEUR(_ val: Double) -> String {
        String(format: "%+.2f €", val).replacingOccurrences(of: ".", with: ",")
    }

    func formatTimestamp(_ sec: Double) -> String {
        let s = max(0, sec)
        let mins = Int(s) / 60
        let rem = s - Double(mins * 60)
        return String(format: "%02d:%04.1f", mins, rem)
    }
}

struct EditSingleHitView: View {
    @State private var timestamp: Double
    @State private var amountText: String
    @State private var cardName: String
    let eventId: UUID
    let duration: Double
    let onSave: (TimedHitEvent) -> Void
    let onDelete: () -> Void

    init(event: TimedHitEvent, duration: Double, onSave: @escaping (TimedHitEvent) -> Void, onDelete: @escaping () -> Void) {
        self.eventId = event.id
        self.duration = duration
        self.onSave = onSave
        self.onDelete = onDelete
        _timestamp = State(initialValue: event.timestamp)
        _amountText = State(initialValue: String(format: "%.2f", event.amountEUR).replacingOccurrences(of: ".", with: ","))
        _cardName = State(initialValue: event.cardName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Calage précis sur la vidéo") {
                    HStack {
                        Button("-0,2 s") { timestamp = max(0.05, timestamp - 0.2) }
                            .buttonStyle(KardsQuietStyle())
                        Spacer()
                        Text(String(format: "%.1f s", timestamp))
                            .font(.headline.monospacedDigit())
                        Spacer()
                        Button("+0,2 s") { timestamp = min(max(duration - 0.1, 0.1), timestamp + 0.2) }
                            .buttonStyle(KardsQuietStyle())
                    }
                }
                Section("Montant & Carte") {
                    TextField("Montant (€)", text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("Nom de carte", text: $cardName)
                }
                Section {
                    Button("Supprimer ce hit", role: .destructive) {
                        onDelete()
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Ajuster le hit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 1.0
                        onSave(TimedHitEvent(id: eventId, timestamp: timestamp, amountEUR: max(0.01, amt), cardName: cardName))
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

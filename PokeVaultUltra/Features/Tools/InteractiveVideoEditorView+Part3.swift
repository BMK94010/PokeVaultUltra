import SwiftUI
import AVFoundation
import PhotosUI
import Photos

extension InteractiveVideoEditorView {
    var boosterSettingsSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Changer le Booster Ouvert (Catalogue FR / JP)") {
                    TextField("Nom du booster (ex : 151 FR, Mega Brave JP…)", text: $vm.project.boosterTitle)
                        .font(.subheadline.bold())

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(BoosterPreset.catalog) { preset in
                                Button {
                                    vm.project.applyBoosterPreset(preset)
                                    Haptics.selection()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.languageTag)
                                            .font(.system(size: 9, weight: .black))
                                            .foregroundStyle(preset.languageTag == "JP" ? KardsTokens.warning : KardsTokens.accent())
                                        Text(preset.name)
                                            .font(.caption.bold())
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(formatEUR(preset.defaultPriceEUR))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        vm.project.boosterTitle == preset.name
                                            ? KardsTokens.accent().opacity(0.18)
                                            : Color.secondary.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Coût & Mode Multi-Boosters") {
                    HStack {
                        Text("Prix unitaire (€)")
                        Spacer()
                        TextField("5,50", value: $vm.project.boosterCostEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Stepper("Nombre de boosters : \(vm.project.boostersCount)", value: $vm.project.boostersCount, in: 1...36)
                    if vm.project.boostersCount > 1 {
                        Stepper("Booster en cours : \(vm.project.currentBoosterIndex) / \(vm.project.boostersCount)", value: $vm.project.currentBoosterIndex, in: 1...vm.project.boostersCount)
                    }
                    HStack {
                        Text("Coût total seuil jauge")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(formatEUR(vm.project.totalBoosterCostEUR))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(KardsTokens.warning)
                    }
                }

                Section("Thème Visuel de la Jauge (1 Tap)") {
                    Picker("Style HUD", selection: $vm.project.hudTheme) {
                        ForEach(GaugeHUDTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Textes Visuels ASMR (Sans Voix)") {
                    Toggle("Hook visuel 3s", isOn: $vm.project.showHookOverlay)
                    if vm.project.showHookOverlay {
                        TextField("Texte du Hook", text: $vm.project.hookText)
                    }
                    Toggle("Outro pokepoka.com", isOn: $vm.project.showOutroOverlay)
                    if vm.project.showOutroOverlay {
                        TextField("Texte Outro", text: $vm.project.outroText)
                    }
                }

                Section("Overlays & Audio") {
                    Toggle("Jauge Rentabilité haut-droite", isOn: $vm.project.showGaugeOverlay)
                    Toggle("Animation centrale +XX €", isOn: $vm.project.showCentralPopups)
                    Toggle("Sons « gling » & Maxi Hit (> 50 €)", isOn: $vm.project.includeSoundEffects)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Habillage vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        vm.project.saveToDisk()
                        vm.showBoosterSettings = false
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    var customHitSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Ajouter un hit à \(formatTimestamp(vm.currentTime))") {
                    TextField("Montant en € (ex : 14,50)", text: $customAmountText)
                        .keyboardType(.decimalPad)
                        .font(.title3.bold())

                    TextField("Nom de carte (optionnel)", text: $customCardName)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["Holo", "Reverse", "EX", "AR", "Full Art", "SIR", "Gold"], id: \.self) { tag in
                                Button(tag) {
                                    customCardName = tag
                                    Haptics.selection()
                                }
                                .buttonStyle(KardsQuietStyle())
                            }
                        }
                    }
                }

                Section {
                    Button {
                        let parsed = Double(customAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if parsed > 0 {
                            vm.addQuickHit(amountEUR: parsed, cardName: customCardName.trimmingCharacters(in: .whitespaces))
                            vm.closeCustomHitSheet(resumeIfNeeded: true)
                        }
                    } label: {
                        Text("Ajouter à la jauge")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled((Double(customAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0) <= 0)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Montant libre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { vm.closeCustomHitSheet(resumeIfNeeded: true) }
                }
            }
        }
        .presentationDetents([.medium])
    }

    var hitsListSheet: some View {
        NavigationStack {
            List {
                Group {
                if vm.project.events.isEmpty {
                    Text("Aucun hit posé. Lance la lecture et appuie sur les boutons +0,50 € → +50 € au moment de chaque carte !")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vm.project.events) { ev in
                        HStack {
                            Text(formatTimestamp(ev.timestamp))
                                .font(.caption.monospaced())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(KardsTokens.surfaceElevated, in: Capsule())

                            VStack(alignment: .leading) {
                                Text(ev.formattedDelta)
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(ev.tier == .maxiHit ? KardsTokens.loss : (ev.tier == .bigHit ? KardsTokens.warning : KardsTokens.gain))
                                if !ev.cardName.isEmpty {
                                    Text(ev.cardName).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Modifier") {
                                vm.showHitsListSheet = false
                                vm.editingEvent = ev
                            }
                            .buttonStyle(KardsQuietStyle())
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let ev = vm.project.events[i]
                            vm.deleteEvent(ev)
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Hits sur la timeline (\(vm.project.events.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { vm.showHitsListSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    func editSingleHitSheet(event: TimedHitEvent) -> some View {
        EditSingleHitView(event: event, duration: vm.duration) { updated in
            vm.updateEvent(updated)
            vm.seek(to: updated.timestamp)
            vm.editingEvent = nil
        } onDelete: {
            vm.deleteEvent(event)
            vm.editingEvent = nil
        }
    }

    var exportSheet: some View {
        NavigationStack {
            VStack(spacing: 18) {
                let finalSnap = vm.project.snapshot(at: vm.duration > 0 ? vm.duration : 999)

                VStack(spacing: 8) {
                    HStack {
                        KardsStatTile(label: "Total Cotes", value: formatEUR(finalSnap.totalValueEUR), tint: KardsTokens.accent())
                        KardsStatTile(
                            label: "Bilan Net",
                            value: formatSignedEUR(finalSnap.netResultEUR),
                            tint: finalSnap.isProfitable ? KardsTokens.gain : KardsTokens.loss
                        )
                    }
                    Text("\(vm.project.events.count) animations centrales +XX € · Sons ASMR + gling/Maxi Hit · MP4 1080×1920")
                        .font(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                if vm.isExporting {
                    VStack(spacing: 10) {
                        ProgressView(value: vm.exportProgress)
                            .tint(KardsTokens.gain)
                        Text("Rendu MP4 1080×1920 en cours… \(Int(vm.exportProgress * 100)) %")
                            .font(.subheadline.bold())
                            .monospacedDigit()
                    }
                    .kardsCard()
                } else if let outURL = vm.exportedVideoURL {
                    VStack(spacing: 12) {
                        Label("Vidéo finale prête & enregistrée !", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(KardsTokens.gain)

                        HStack(spacing: 10) {
                            Button {
                                if let saved = cloudStore.videos.first(where: { $0.localURL == outURL }) {
                                    Task {
                                        let msg = await SocialPublisherService.publish(video: saved, platform: .tiktok)
                                        vm.showToast(msg)
                                    }
                                } else {
                                    shareURL = ShareableURL(url: outURL)
                                }
                            } label: {
                                Label("TikTok", systemImage: "music.note")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            Button {
                                if let saved = cloudStore.videos.first(where: { $0.localURL == outURL }) {
                                    Task {
                                        let msg = await SocialPublisherService.publish(video: saved, platform: .youtubeShorts)
                                        vm.showToast(msg)
                                    }
                                } else {
                                    shareURL = ShareableURL(url: outURL)
                                }
                            } label: {
                                Label("Shorts", systemImage: "play.rectangle.fill")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(KardsTokens.loss, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }

                        Button {
                            shareURL = ShareableURL(url: outURL)
                        } label: {
                            Label("Partager / Enregistrer Fichiers", systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .kardsCard()
                } else {
                    if let err = vm.exportError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(KardsTokens.loss)
                    }

                    Button {
                        vm.runExport()
                    } label: {
                        Label("Exporter MP4 1080×1920", systemImage: "sparkles")
                            .font(.headline)
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())
                }

                Spacer()
            }
            .padding(16)
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Exporter la vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { vm.showExportSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Helpers

    func loadPickedPhotoVideo(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let importsDir = SocialVideoCloudStore.videosDirectory.appendingPathComponent("imports", isDirectory: true)
        try? FileManager.default.createDirectory(at: importsDir, withIntermediateDirectories: true)
        let dest = importsDir.appendingPathComponent("import_\(UUID().uuidString.prefix(8)).mp4")
        do {
            try data.write(to: dest, options: .atomic)
            await MainActor.run {
                vm.loadVideo(url: dest)
                vm.showToast("Vidéo importée — prête pour la jauge !")
            }
        } catch {
            await MainActor.run {
                vm.showToast("Erreur import vidéo")
            }
        }
    }

    func formatEUR(_ val: Double) -> String {
        String(format: "%.2f €", val).replacingOccurrences(of: ".", with: ",")
    }
}

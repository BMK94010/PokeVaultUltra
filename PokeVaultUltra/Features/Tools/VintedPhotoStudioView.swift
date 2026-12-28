import PhotosUI
import SwiftData
import SwiftUI

/// Vinted photo studio: front, back, then the card list. Separate from the OBS module (no overlay, no stream).
struct VintedPhotoStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    /// Set when the studio is opened for one card (after a scan): the pair is saved to it without the card list.
    var preselectedItem: StockItem?
    @StateObject private var camera = VintedPhotoCamera()
    @ObservedObject private var gallery = VaultPhotoGalleryStore.shared

    @State private var flow = VintedPhotoPairFlow()
    @State private var pickerItem: PhotosPickerItem?
    @State private var showLinker = false
    @State private var showGallery = false
    @State private var isSaving = false
    @State private var status: String?
    @State private var photoError: String?

    private typealias Side = VintedPhotoPairFlow.Side

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: KardsMetrics.s4) {
                topBar
                steps
                viewfinder
                if let status {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(KardsFont.caption)
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                controls.disabled(isSaving || pickerItem != nil || camera.isCapturing)
            }
            .padding(.horizontal, KardsMetrics.s4)
            .padding(.bottom, KardsMetrics.s3)
        }
        .preferredColorScheme(.dark)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            defer { if !Task.isCancelled { self.pickerItem = nil } }
            do {
                guard let data = try await pickerItem.loadTransferable(type: Data.self),
                      let image = await ImageCacheManager.importPhoto(data) else { throw CocoaError(.fileReadCorruptFile) }
                guard !Task.isCancelled else { return }
                add(image)
            } catch {
                if !Task.isCancelled { photoError = "Impossible de lire la photo. Essaie une autre image." }
            }
        }
        .alert("Photo non traitée", isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
            Button("OK") { photoError = nil }
        } message: { Text(photoError ?? "") }
        .sheet(isPresented: $showLinker) {
            if let front = flow.front, let back = flow.back {
                VintedPhotoPairLinkSheet(front: front, back: back, isSaving: isSaving) { item in
                    save(front: front, back: back, to: item)
                } onRetake: {
                    showLinker = false
                    flow.reset()
                }
            }
        }
        .sheet(isPresented: $showGallery) { LiveCardPhotoStudioView() }
    }

    private var topBar: some View {
        HStack(spacing: KardsMetrics.s2) {
            Button("Fermer") { dismiss() }
                .font(KardsFont.cardTitle)
                .foregroundStyle(.white)
                .frame(minHeight: 44)
            Spacer()
            Text(preselectedItem?.name ?? "Studio photo")
                .lineLimit(1)
                .font(KardsFont.cardTitle)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            circleButton(camera.isTorchOn ? "bolt.fill" : "bolt.slash.fill",
                         label: camera.isTorchOn ? "Éteindre la lampe" : "Allumer la lampe") { camera.toggleTorch() }
            circleButton("photo.stack", label: "Ouvrir la galerie du studio") { showGallery = true }
        }
    }

    private var steps: some View {
        HStack(spacing: KardsMetrics.s2) {
            step(1, "Devant", done: flow.front != nil, current: flow.nextSide == .front)
            step(2, "Dos", done: flow.back != nil, current: flow.nextSide == .back)
            step(3, "Fiche", done: false, current: flow.isComplete)
        }
    }

    private func step(_ number: Int, _ title: String, done: Bool, current: Bool) -> some View {
        HStack(spacing: KardsMetrics.s1) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle\(current ? ".fill" : "")")
            Text(title)
        }
        .font(KardsFont.caption)
        .foregroundStyle(current || done ? Color.white : Color.white.opacity(0.6))
        .padding(.horizontal, KardsMetrics.s3)
        .frame(maxWidth: .infinity, minHeight: 36)
        .background(Color.white.opacity(current ? 0.22 : 0.08), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Étape \(number), \(title)\(done ? ", faite" : current ? ", en cours" : "")")
    }

    private var viewfinder: some View {
        ZStack {
            switch camera.availability {
            case .ready:
                VintedPhotoCameraPreview(session: camera.session)
                    .accessibilityLabel("Aperçu de la caméra")
            case .checking:
                ProgressView().tint(.white)
            case .denied:
                notice("Caméra non autorisée",
                       "Autorise la caméra dans Réglages > KARDS, ou importe tes photos avec le bouton en bas à gauche.")
            case .unavailable:
                notice("Caméra indisponible", "Importe les photos du devant et du dos avec le bouton en bas à gauche.")
            }
            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                .strokeBorder(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                .aspectRatio(63.0 / 88.0, contentMode: .fit)
                .padding(KardsMetrics.s8)
                .accessibilityHidden(true)
            VStack {
                Text(prompt)
                    .font(KardsFont.cardTitle)
                    .foregroundStyle(.white)
                    .padding(.horizontal, KardsMetrics.s4)
                    .padding(.vertical, KardsMetrics.s2)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .padding(.top, KardsMetrics.s3)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
    }

    private var prompt: String {
        switch flow.nextSide {
        case .front: return "1 · Photo du devant"
        case .back: return "2 · Photo du dos"
        case nil: return "3 · Choisis la fiche"
        }
    }

    private func notice(_ title: String, _ message: String) -> some View {
        VStack(spacing: KardsMetrics.s2) {
            Image(systemName: "camera.fill").font(.largeTitle)
            Text(title).font(KardsFont.cardTitle)
            Text(message).font(KardsFont.caption).multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .padding(KardsMetrics.s10)
    }

    private var controls: some View {
        HStack(alignment: .center) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                VStack(spacing: KardsMetrics.s1) {
                    Image(systemName: "photo.on.rectangle").font(.title3)
                    Text("Importer").font(KardsFont.micro)
                }
                .foregroundStyle(.white)
                .frame(width: 76, height: 60)
            }
            .disabled(flow.isComplete)
            .accessibilityLabel("Importer la photo \(flow.nextSide == .back ? "du dos" : "du devant")")

            Spacer()
            shutter
            Spacer()

            HStack(spacing: KardsMetrics.s1) {
                thumbnail(.front, flow.front)
                thumbnail(.back, flow.back)
            }
            .frame(width: 92)
        }
    }

    @ViewBuilder
    private var shutter: some View {
        if flow.isComplete {
            Button {
                if let preselectedItem, let front = flow.front, let back = flow.back {
                    save(front: front, back: back, to: preselectedItem)
                } else {
                    showLinker = true
                }
            } label: {
                Label("Associer", systemImage: "link")
                    .font(KardsFont.cardTitle)
                    .foregroundStyle(.black)
                    .padding(.horizontal, KardsMetrics.s5)
                    .frame(height: 56)
                    .background(Color.white, in: Capsule())
            }
            .accessibilityLabel("Associer les deux photos à une fiche")
        } else {
            Button {
                Haptics.impact(.medium)
                camera.capture { image in
                    if let image { add(image) }
                }
            } label: {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 4).frame(width: 76, height: 76)
                    Circle().fill(Color.white).frame(width: 60, height: 60)
                }
            }
            .disabled(camera.availability != .ready || camera.isCapturing)
            .opacity(camera.availability == .ready ? 1 : 0.35)
            .accessibilityLabel("Prendre la photo \(flow.nextSide == .back ? "du dos" : "du devant")")
        }
    }

    private func thumbnail(_ side: Side, _ image: UIImage?) -> some View {
        Button {
            flow.retake(side)
            status = nil
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Text(side == .front ? "1" : "2").font(KardsFont.micro).foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: 34, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            .frame(minWidth: 44, minHeight: 60)
            .contentShape(Rectangle())
        }
        .disabled(image == nil)
        .accessibilityLabel(image == nil ? "\(side.rawValue) : pas encore de photo" : "Reprendre la photo : \(side.rawValue)")
    }

    private func circleButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(KardsFont.cardTitle)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.14), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private func add(_ image: UIImage) {
        status = nil
        flow.add(image.kardsUpright(maxDimension: ImageCacheManager.photoMaxDimension))
        Haptics.notification(.success)
        guard flow.isComplete else { return }
        if let preselectedItem, let front = flow.front, let back = flow.back {
            save(front: front, back: back, to: preselectedItem)
        } else {
            showLinker = true
        }
    }

    private func save(front: UIImage, back: UIImage, to item: StockItem?) {
        guard !isSaving else { return }
        isSaving = true
        Task { @MainActor in
            let saved = await gallery.addPair(front: front, back: back, to: item, context: modelContext)
            isSaving = false
            showLinker = false
            guard saved else {
                photoError = "Enregistrement impossible, réessaie."
                return
            }
            flow.reset()
            if let item { container.proposeNextStep(after: .photosLinked(itemID: item.id)) }
            status = item.map { "2 photos associées à « \($0.name) »" } ?? "2 photos gardées dans la galerie"
            Haptics.notification(.success)
            if preselectedItem != nil { dismiss() }
        }
    }
}

import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import PhotosUI
import CoreTransferable

struct StickerPackDetailView: View {
    @State private var pack: StickerPack
    let onChange: () -> Void
    @State private var showingStickerPicker = false
    @State private var showingTrayPicker = false
    @State private var showingStickerSource = false
    @State private var showingTraySource = false
    @State private var showingStickerPhotos = false
    @State private var showingTrayPhotos = false
    @State private var selectedStickerPhotos: [PhotosPickerItem] = []
    @State private var selectedTrayPhoto: PhotosPickerItem?
    @State private var showingImportOptions = false
    @State private var importURLs: [URL] = []
    @State private var scopedImportURLs: [URL] = []
    @State private var importIndex = 0
    @State private var importSettings: [ImportSettings] = []
    @State private var showingFileOrderReview = false
    @State private var showingInfo = false
    @State private var showingStickerShare = false
    @State private var showingPackShare = false
    @State private var selectedSticker: Sticker?
    @State private var previewSticker: Sticker?
    @State private var stickerToDelete: Sticker?
    @State private var showingStickerDeleteConfirmation = false
    @State private var errorMessage: String?
    @State private var isBusy = false
    @State private var audioPlayer: AVAudioPlayer?
    @State private var refreshToken = 0

    private struct ImportSettings {
        let caption: String
        let audio: Data?
        let includeVideoAudio: Bool
    }

    init(pack: StickerPack, onChange: @escaping () -> Void) {
        _pack = State(initialValue: pack)
        self.onChange = onChange
    }

    var body: some View {
        let _ = refreshToken
        GeometryReader { geometry in
            let horizontalPadding: CGFloat = 16
            let spacing: CGFloat = 12
            let availableWidth = max(1, geometry.size.width - horizontalPadding * 2)
            let columnCount = max(1, min(5, Int((availableWidth + spacing) / 112)))
            let tileSize = max(1, (availableWidth - CGFloat(columnCount - 1) * spacing) / CGFloat(columnCount))
            let columns = Array(repeating: GridItem(.fixed(tileSize), spacing: spacing), count: columnCount)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 14) {
                        if let image = pack.trayImage.image {
                            Image(uiImage: image)
                                .resizable().scaledToFit()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(pack.name).font(.headline).lineLimit(2)
                            Text(pack.publisher).font(.subheadline).foregroundStyle(.secondary)
                            Text("\(pack.stickers.count) / \(Limits.MaxStickersPerPack) sticker · \(pack.formattedSize)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if pack.animated {
                            Image(systemName: "play.circle.fill")
                                .foregroundStyle(.blue)
                                .accessibilityLabel("Pacchetto animato")
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))

                    if pack.stickers.isEmpty {
                        ContentUnavailableView {
                            Label("Nessuno sticker", systemImage: "face.smiling")
                        } description: {
                            Text("Aggiungi immagini o animazioni al pacchetto.")
                        } actions: {
                            Button("Aggiungi sticker") { showingStickerSource = true }
                                .buttonStyle(.borderedProminent)
                                .disabled(isBusy)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Sticker").font(.headline)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
                                ForEach(Array(pack.stickers.enumerated()), id: \.offset) { index, sticker in
                                    Button { previewSticker = sticker } label: {
                                        StickerTile(sticker: sticker)
                                            .frame(width: tileSize, height: tileSize)
                                    }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Apri sticker \(index + 1)")
                                        .contextMenu {
                                            Button { sticker.copyToPasteboardAsImage() } label: { Label("Copia", systemImage: "doc.on.doc") }
                                            Button { selectedSticker = sticker; showingStickerShare = true } label: { Label("Condividi", systemImage: "square.and.arrow.up") }
                                            if let sound = sticker.soundData, sound.type == .m4a {
                                                Button { play(sound) } label: { Label("Riproduci audio", systemImage: "waveform") }
                                            }
                                            Button(role: .destructive) {
                                                stickerToDelete = sticker
                                                showingStickerDeleteConfirmation = true
                                            } label: { Label("Elimina sticker", systemImage: "trash") }
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(horizontalPadding)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(Color(uiColor: .systemGroupedBackground))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: sendToWhatsApp) {
                    Label("Aggiungi a WhatsApp", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.05, green: 0.52, blue: 0.92))
                .disabled(!Interoperability.canSend() || pack.stickers.count < Limits.MinStickersPerPack || isBusy)
                Button { showingPackShare = true } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.headline)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.bordered)
                .disabled(pack.stickers.isEmpty || isBusy)
                .accessibilityLabel("Condividi sticker")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .overlay {
            if isBusy {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    ProgressView("Preparazione…")
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .navigationTitle(pack.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showingStickerSource = true } label: { Label("Aggiungi sticker", systemImage: "plus") }
                        .disabled(pack.stickers.count >= Limits.MaxStickersPerPack || isBusy)
                    Button { showingTraySource = true } label: { Label("Cambia icona pacchetto", systemImage: "photo") }
                        .disabled(isBusy)
                    Button { showingInfo = true } label: { Label("Informazioni", systemImage: "info.circle") }
                } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            }
        }
        .onChange(of: selectedStickerPhotos) { _, items in
            guard !items.isEmpty else { return }
            showingImportOptions = true
        }
        .onChange(of: selectedTrayPhoto) { _, item in
            guard let item else { return }
            importTrayPhoto(item)
        }
        .confirmationDialog("Da dove vuoi importare gli sticker?", isPresented: $showingStickerSource, titleVisibility: .visible) {
            Button("Galleria") { showingStickerPhotos = true }
            Button("File") { showingStickerPicker = true }
            Button("Annulla", role: .cancel) { }
        } message: {
            if pack.animated {
                Text("Per i pacchetti animati scegli un video o una GIF dalla galleria, oppure un video o un'immagine animata da File.")
            }
        }
        .confirmationDialog("Da dove vuoi scegliere l'icona?", isPresented: $showingTraySource, titleVisibility: .visible) {
            Button("Galleria") { showingTrayPhotos = true }
            Button("File") { showingTrayPicker = true }
            Button("Annulla", role: .cancel) { }
        }
        .photosPicker(isPresented: $showingStickerPhotos, selection: $selectedStickerPhotos,
                      maxSelectionCount: max(1, Limits.MaxStickersPerPack - pack.stickers.count),
                      selectionBehavior: .ordered, matching: pack.animated ? .any(of: [.images, .videos]) : .images,
                      preferredItemEncoding: .current)
        .photosPicker(isPresented: $showingTrayPhotos, selection: $selectedTrayPhoto, matching: .images)
        .fileImporter(isPresented: $showingStickerPicker,
                      allowedContentTypes: pack.animated ? [.image, .movie, .video] : [.image],
                      allowsMultipleSelection: true, onCompletion: handleStickerSelection)
        .fileImporter(isPresented: $showingTrayPicker, allowedContentTypes: [.image], allowsMultipleSelection: false, onCompletion: handleTraySelection)
        .sheet(isPresented: $showingImportOptions, onDismiss: {
            if !isBusy { clearImportSelection() }
        }) {
            if showingFileOrderReview {
                importFileOrderView
            } else {
                let total = importURLs.count + selectedStickerPhotos.count
                let fileURL = importURLs.indices.contains(importIndex) ? importURLs[importIndex] : nil
                let photoIndex = importIndex - importURLs.count
                let photo = selectedStickerPhotos.indices.contains(photoIndex) ? selectedStickerPhotos[photoIndex] : nil
                if importIndex < total {
                    StickerImportOptionsView(count: total, position: importIndex + 1,
                                             animated: pack.animated,
                                             hasVideo: fileURL.map { AnimatedStickerImporter.isVideoFile($0) } ?? photo.map { $0.isVideo } ?? false,
                                             fileURL: fileURL, photo: photo) { caption, audio, includeVideoAudio in
                        importSettings.append(ImportSettings(caption: caption, audio: audio, includeVideoAudio: includeVideoAudio))
                        if importIndex + 1 < total {
                            importIndex += 1
                        } else {
                            isBusy = true
                            showingImportOptions = false
                            importSelection(settings: importSettings)
                        }
                    }
                    .id(importIndex)
                }
            }
        }
        .alert("Eliminare lo sticker?", isPresented: $showingStickerDeleteConfirmation, presenting: stickerToDelete) { sticker in
            Button("Elimina", role: .destructive) {
                do { try deleteSticker(sticker) }
                catch { errorMessage = error.localizedDescription }
                stickerToDelete = nil
            }
            Button("Annulla", role: .cancel) { stickerToDelete = nil }
        } message: { _ in
            Text("Lo sticker verrà eliminato dal pacchetto.")
        }
        .sheet(item: $previewSticker) { sticker in
            StickerPreviewView(sticker: sticker) { try deleteSticker(sticker) }
        }
        .sheet(isPresented: $showingInfo) { PackInfoView(pack: pack).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showingStickerShare) {
            if let image = selectedSticker?.imageData.image { ActivitySheet(items: [image]) }
        }
        .sheet(isPresented: $showingPackShare) {
            ActivitySheet(items: pack.stickers.compactMap { $0.imageData.image })
        }
        .alert("Attenzione", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var importFileOrderView: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(importURLs, id: \.self) { url in
                        HStack(spacing: 12) {
                            Text("\((importURLs.firstIndex(of: url) ?? 0) + 1)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(url.lastPathComponent).lineLimit(2)
                        }
                    }
                    .onMove { importURLs.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text("Ordine degli sticker")
                } footer: {
                    Text("I file sono ordinati per nome. Trascina gli elementi per modificare l'ordine.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Ordina file")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { showingImportOptions = false } }
                ToolbarItem(placement: .confirmationAction) { Button("Avanti") { showingFileOrderReview = false } }
            }
        }
    }

    private func handleStickerSelection(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard !urls.isEmpty else { return }
            let available = max(0, Limits.MaxStickersPerPack - pack.stickers.count)
            guard urls.count <= available else {
                errorMessage = "Puoi aggiungere al massimo \(available) sticker. Seleziona meno file."
                return
            }
            importURLs = urls.enumerated().sorted { left, right in
                let comparison = left.element.lastPathComponent.localizedStandardCompare(right.element.lastPathComponent)
                return comparison == .orderedSame ? left.offset < right.offset : comparison == .orderedAscending
            }.map(\.element)
            scopedImportURLs = urls.filter { $0.startAccessingSecurityScopedResource() }
            showingFileOrderReview = urls.count > 1
            showingImportOptions = true
        } catch { errorMessage = error.localizedDescription }
    }

    private func clearImportSelection() {
        scopedImportURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        scopedImportURLs = []
        importURLs = []
        selectedStickerPhotos = []
        importIndex = 0
        importSettings = []
        showingFileOrderReview = false
    }

    private func importSelection(settings: [ImportSettings]) {
        let urls = importURLs
        let photos = selectedStickerPhotos
        let animated = pack.animated
        Task {
            var converted: [(Data, ImageDataExtension, Data?)] = []
            var failures: [String] = []

            for (index, url) in urls.enumerated() {
                do {
                    let options = settings[index]
                    let result = try await Task.detached(priority: .userInitiated) {
                        let (data, type) = try await StickerImageImporter.load(url, animated: animated, caption: options.caption)
                        let sound = options.includeVideoAudio
                            ? try await StickerAudioConverter.opus(from: url) : options.audio
                        return (data, type, sound)
                    }.value
                    converted.append(result)
                } catch {
                    failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            for (index, item) in photos.enumerated() {
                do {
                    let options = settings[urls.count + index]
                    if animated {
                        let url: URL
                        if item.isVideo {
                            guard let video = try await item.loadTransferable(type: GalleryVideo.self) else {
                                throw LibraryError.unsupportedMedia
                            }
                            url = video.url
                        } else {
                            guard let gif = try await item.loadTransferable(type: GalleryGIF.self) else {
                                throw LibraryError.unsupportedMedia
                            }
                            url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("gif")
                            try gif.data.write(to: url, options: .atomic)
                        }
                        defer { try? FileManager.default.removeItem(at: url) }
                        let result = try await Task.detached(priority: .userInitiated) {
                            let (data, type) = try await StickerImageImporter.load(url, animated: true, caption: options.caption)
                            let sound = options.includeVideoAudio
                                ? try await StickerAudioConverter.opus(from: url) : options.audio
                            return (data, type, sound)
                        }.value
                        converted.append(result)
                    } else {
                        guard let data = try await item.loadTransferable(type: Data.self) else {
                            throw LibraryError.unsupportedMedia
                        }
                        let sticker = try await Task.detached(priority: .userInitiated) {
                            try StickerImageImporter.load(data, caption: options.caption)
                        }.value
                        converted.append((sticker.0, sticker.1, options.audio))
                    }
                } catch {
                    failures.append("Elemento della galleria \(index + 1): \(error.localizedDescription)")
                }
            }

            let originalCount = pack.stickers.count
            for (data, type, sound) in converted {
                do {
                    guard pack.stickers.count < Limits.MaxStickersPerPack else { throw StickerPackError.stickersNumOutsideAllowableRange }
                    try pack.addSticker(imageData: data, type: type, emojis: nil, accessibilityText: nil, soundData: sound)
                } catch {
                    failures.append(error.localizedDescription)
                }
            }

            if pack.stickers.count > originalCount {
                do {
                    try StickerLibrary.shared.save(pack)
                    refreshToken += 1
                    onChange()
                } catch {
                    while pack.stickers.count > originalCount { pack.stickers.removeLast() }
                    clearImportSelection()
                    isBusy = false
                    errorMessage = "Impossibile salvare gli sticker: \(error.localizedDescription)"
                    return
                }
            }

            let importedCount = pack.stickers.count - originalCount
            clearImportSelection()
            isBusy = false
            if !failures.isEmpty {
                let details = failures.prefix(3).joined(separator: "\n")
                errorMessage = "Importati \(importedCount) sticker; \(failures.count) elementi non importati.\n\(details)"
            }
        }
    }

    private func importTrayPhoto(_ item: PhotosPickerItem) {
        isBusy = true
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw LibraryError.unsupportedMedia
                }
                let png = try await Task.detached(priority: .userInitiated) {
                    try StickerImageImporter.trayPNG(data)
                }.value
                pack = try StickerLibrary.shared.updateTrayImage(png, for: pack)
                refreshToken += 1
                onChange()
            } catch {
                errorMessage = error.localizedDescription
            }
            selectedTrayPhoto = nil
            isBusy = false
        }
    }

    private func handleTraySelection(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            isBusy = true
            Task {
                do {
                    let png = try await Task.detached(priority: .userInitiated) { try StickerImageImporter.trayPNG(url) }.value
                    pack = try StickerLibrary.shared.updateTrayImage(png, for: pack)
                    refreshToken += 1
                    onChange()
                } catch { errorMessage = error.localizedDescription }
                isBusy = false
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func deleteSticker(_ sticker: Sticker) throws {
        guard let index = pack.stickers.firstIndex(where: { $0 === sticker }) else { return }
        let removed = pack.stickers.remove(at: index)
        do { try StickerLibrary.shared.save(pack); refreshToken += 1; onChange() }
        catch { pack.stickers.insert(removed, at: index); throw error }
    }

    private func play(_ sound: SoundData) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            audioPlayer = try AVAudioPlayer(data: sound.data)
            audioPlayer?.play()
        } catch { errorMessage = error.localizedDescription }
    }

    private func sendToWhatsApp() {
        guard Interoperability.canSend(), pack.stickers.count >= Limits.MinStickersPerPack else { return }
        isBusy = true
        pack.sendToWhatsApp { _ in isBusy = false }
    }
}

private extension PhotosPickerItem {
    var isVideo: Bool {
        supportedContentTypes.contains { $0.conforms(to: .movie) || $0.conforms(to: .video) }
    }
}

private struct GalleryVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            try copy(file)
        }
        FileRepresentation(importedContentType: .video) { file in
            try copy(file)
        }
    }

    private static func copy(_ file: ReceivedTransferredFile) throws -> GalleryVideo {
        let ext = file.file.pathExtension.isEmpty ? "mov" : file.file.pathExtension
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
        try FileManager.default.copyItem(at: file.file, to: url)
        return GalleryVideo(url: url)
    }
}

private struct GalleryGIF: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .gif) { GalleryGIF(data: $0) }
    }
}

import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import ImageIO

struct StickerImportOptionsView: View {
    let count: Int
    let position: Int
    let animated: Bool
    let hasVideo: Bool
    let fileURL: URL?
    let photo: PhotosPickerItem?
    let onImport: (String, Data?, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var audioChoice: AudioChoice = .none
    @State private var audioData: Data?
    @State private var audioName: String?
    @State private var showingAudioPicker = false
    @State private var errorMessage: String?
    @State private var previewImage: UIImage?

    private enum AudioChoice: String, CaseIterable, Identifiable {
        case none, video, file
        var id: Self { self }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        if let previewImage {
                            Image(uiImage: previewImage)
                                .resizable().scaledToFit()
                                .frame(width: 150, height: 150)
                        } else {
                            Image(systemName: hasVideo ? "film" : "photo")
                                .font(.system(size: 48))
                                .foregroundStyle(.secondary)
                                .frame(width: 150, height: 150)
                        }
                        Spacer()
                    }
                    Text(fileURL?.lastPathComponent ?? "Foto \(position)")
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                if !animated {
                    Section("Testo meme facoltativo") {
                        TextField("Aggiungi testo", text: $caption, axis: .vertical)
                            .lineLimit(1...3)
                            .onChange(of: caption) { _, value in caption = String(value.prefix(100)) }
                    }
                }
                Section {
                    Picker("Audio", selection: $audioChoice) {
                        Text("Nessuno").tag(AudioChoice.none)
                        if hasVideo { Text("Audio originale dei video").tag(AudioChoice.video) }
                        Text("File audio").tag(AudioChoice.file)
                    }
                    .pickerStyle(.menu)
                    if audioChoice == .file {
                        Button(audioName ?? "Scegli file audio") { showingAudioPicker = true }
                        if audioData != nil {
                            Button("Rimuovi audio", role: .destructive) {
                                audioData = nil
                                audioName = nil
                                audioChoice = .none
                            }
                        }
                    }
                } footer: {
                    if audioChoice == .video {
                        Text("L'audio verrà estratto da questo video, fino a 10 secondi.")
                    } else if audioChoice == .file {
                        Text("Seleziona un file Opus o M4A compatibile, fino a 10 secondi e 256 KB.")
                    }
                }
            }
            .navigationTitle(count > 1 ? "Sticker \(position) di \(count)" : "Opzioni sticker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(position < count ? "Avanti" : "Importa") { onImport(caption, audioChoice == .file ? audioData : nil, audioChoice == .video) }
                        .disabled(audioChoice == .file && audioData == nil)
                }
            }
            .fileImporter(isPresented: $showingAudioPicker, allowedContentTypes: [.audio, .data], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    _ = try SoundData.soundDataIfCompliant(rawData: data)
                    audioData = data
                    audioName = url.lastPathComponent
                } catch {
                    audioData = nil
                    audioName = nil
                    errorMessage = "File audio non valido o non compatibile. Usa un file Opus o M4A di massimo 10 secondi e 256 KB."
                }
            }
            .alert("Attenzione", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
            .task(id: position) {
                guard !hasVideo else { return }
                do {
                    let data: Data
                    if let fileURL {
                        data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: fileURL) }.value
                    } else if let photo, let photoData = try await photo.loadTransferable(type: Data.self) {
                        data = photoData
                    } else { return }
                    let image = await Task.detached(priority: .userInitiated) {
                        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                                kCGImageSourceCreateThumbnailFromImageAlways: true,
                                kCGImageSourceCreateThumbnailWithTransform: true,
                                kCGImageSourceThumbnailMaxPixelSize: 400
                              ] as CFDictionary) else { return nil as UIImage? }
                        return UIImage(cgImage: thumbnail)
                    }.value
                    if !Task.isCancelled { previewImage = image }
                } catch { }
            }
        }
    }
}

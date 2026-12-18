import SwiftUI
import AVFoundation

extension Sticker: Identifiable {}

struct StickerPreviewView: View {
    let sticker: Sticker
    let onDelete: () throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showingShare = false
    @State private var showingDeleteConfirmation = false
    @State private var errorMessage: String?
    @State private var audioPlayer: AVAudioPlayer?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)
                GeometryReader { geometry in
                    if let image = sticker.imageData.image {
                        AnimatedImagePreview(image: image)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 360)
                .padding(24)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    Button { sticker.copyToPasteboardAsImage() } label: {
                        Label("Copia", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    Button { showingShare = true } label: {
                        Label("Condividi", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                }
                if let sound = sticker.soundData, sound.type == .m4a {
                    Button { play(sound) } label: {
                        Label("Riproduci audio", systemImage: "waveform")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Sticker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) { showingDeleteConfirmation = true } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Elimina sticker")
                }
            }
            .alert("Eliminare lo sticker?", isPresented: $showingDeleteConfirmation) {
                Button("Elimina", role: .destructive) {
                    do {
                        try onDelete()
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Annulla", role: .cancel) { }
            } message: {
                Text("Lo sticker verrà eliminato dal pacchetto.")
            }
            .alert("Attenzione", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(isPresented: $showingShare) {
                if let image = sticker.imageData.image { ActivitySheet(items: [image]) }
            }
        }
    }

    private func play(_ sound: SoundData) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            audioPlayer = try AVAudioPlayer(data: sound.data)
            audioPlayer?.play()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

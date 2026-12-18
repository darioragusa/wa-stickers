import SwiftUI

struct PackInfoView: View {
    let pack: StickerPack
    var body: some View {
        NavigationStack {
            List {
                if let image = pack.trayImage.image {
                    HStack { Spacer(); Image(uiImage: image).resizable().scaledToFit().frame(width: 96, height: 96); Spacer() }
                }
                LabeledContent("Autore", value: pack.publisher)
                LabeledContent("Sticker", value: "\(pack.stickers.count)")
                LabeledContent("Dimensione", value: pack.formattedSize)
                LabeledContent("Formato", value: pack.animated ? "WebP animato" : "PNG statico")
                Section {
                    Text("Dopo aver aggiunto il pacchetto a WhatsApp, potrai inviare gli sticker nelle chat. Per rimuoverlo, usa il pannello I miei sticker in WhatsApp.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Informazioni")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

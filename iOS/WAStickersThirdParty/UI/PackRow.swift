import SwiftUI

struct PackRow: View {
    let pack: StickerPack

    var body: some View {
        HStack(spacing: 12) {
            if let image = pack.trayImage.image {
                Image(uiImage: image)
                    .resizable().scaledToFit()
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(pack.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text("\(pack.publisher) · \(pack.stickers.count) sticker · \(pack.formattedSize)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 5) {
                    ForEach(Array(pack.stickers.prefix(4).enumerated()), id: \.offset) { item in
                        let sticker = item.element
                        if let image = sticker.imageData.image {
                            Image(uiImage: image).resizable().scaledToFit().frame(width: 27, height: 27)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

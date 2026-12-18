import SwiftUI

struct StickerTile: View {
    let sticker: Sticker
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16).fill(Color(uiColor: .secondarySystemGroupedBackground))
                if let image = sticker.imageData.image {
                    AnimatedImagePreview(image: image)
                        .frame(width: max(0, geometry.size.width - 16), height: max(0, geometry.size.height - 16))
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
                if sticker.soundData != nil {
                    Image(systemName: "waveform.circle.fill")
                        .font(.title3).foregroundStyle(.white, .black.opacity(0.65)).padding(5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

import SwiftUI

struct AnimatedImagePreview: UIViewRepresentable {
    let image: UIImage
    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        return view
    }
    func updateUIView(_ view: UIImageView, context: Context) {
        if view.image !== image { view.image = image }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIImageView, context: Context) -> CGSize? {
        let imageSize = image.size
        if let width = proposal.width, let height = proposal.height {
            return CGSize(width: width, height: height)
        }
        guard imageSize.width > 0, imageSize.height > 0 else { return nil }
        if let width = proposal.width {
            return CGSize(width: width, height: width * imageSize.height / imageSize.width)
        }
        if let height = proposal.height {
            return CGSize(width: height * imageSize.width / imageSize.height, height: height)
        }
        return imageSize
    }
}

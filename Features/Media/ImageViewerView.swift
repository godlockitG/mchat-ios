import SwiftUI
import UIKit
import SDWebImage

/// Полноэкранный просмотр изображения: зум щипком/двойным тапом/колесиком, сохранение в Фото.
struct ZoomableImageView: View {
    let attachment: Attachment
    let url: URL
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var image: UIImage?
    @State private var loading = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image = image {
                ZoomableScrollView(image: image).ignoresSafeArea()
            } else if loading {
                ProgressView().tint(.white).scaleEffect(1.2)
            } else {
                VStack(spacing: 12) {
                    Text("Не удалось открыть изображение").foregroundColor(.white)
                    GhostButton(title: "Повторить") { load() }
                }
            }
            VStack {
                HStack(spacing: 10) {
                    RoundIconButton(systemName: "xmark", label: "Закрыть", size: 40, tint: .white,
                                    background: Color.black.opacity(0.45), action: onDismiss)
                    Text(attachment.name)
                        .font(appFont(app.appearance.font, size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    if let image = image {
                        Button {
                            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                            app.toast = "Фото сохранено в медиатеку"
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.black.opacity(0.45)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Сохранить в Фото"))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                Spacer()
                Text("Масштаб: щипок, двойной тап или колесико")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.bottom, 10)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if image == nil { load() }
        }
    }

    private func load() {
        loading = true
        SDWebImageManager.shared.loadImage(with: url, options: [], progress: nil) { img, _, _, _, _, _ in
            DispatchQueue.main.async {
                self.image = img
                self.loading = false
            }
        }
    }
}

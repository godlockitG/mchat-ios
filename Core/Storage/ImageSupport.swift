import Foundation
import SDWebImage
import SDWebImageWebPCoder

/// Настройка загрузчика изображений SDWebImage:
/// - декодер WebP (включая анимированный) — UIKit сам WebP не читает;
/// - Cookie сессии для запросов картинок/аватаров/стикеров.
/// GIF и анимированный WebP проигрываются через WebImage(customLoopCount:).
enum ImageSupport {
    private static var configured = false

    static func configure() {
        guard !configured else { return }
        configured = true
        SDImageCodersManager.shared.addCoder(SDImageWebPCoder.shared)
        SDWebImageDownloader.shared.setValue("image/webp,image/apng,image/*,*/*;q=0.8",
                                             forHTTPHeaderField: "Accept")
    }

    static func setCookieHeader(_ header: String) {
        SDWebImageDownloader.shared.setValue(header.isEmpty ? nil : header, forHTTPHeaderField: "Cookie")
    }
}

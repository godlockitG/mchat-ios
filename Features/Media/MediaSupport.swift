import SwiftUI
import UIKit
import AVFoundation
import SDWebImage
import SDWebImageSwiftUI

// MARK: - Анимированные картинки (GIF / WebP) с паузой вне экрана

/// WebImage с управлением анимацией:
/// - playOnce = true  → проиграть один раз (.customLoopCount(1));
/// - playOnce = false → циклично;
/// - onDisappear → пауза (LazyVStack не держит анимацию вне видимости).
struct AnimatedWebImage: View {
    let url: URL?
    var playOnce: Bool = false
    var contentMode: ContentMode = .fit
    @State private var isAnimating = true

    var body: some View {
        WebImage(url: url, isAnimating: $isAnimating)
            .resizable()
            .aspectRatio(contentMode: contentMode)
            .customLoopCount(playOnce ? 1 : 0)
            .onAppear { isAnimating = true }
            .onDisappear { isAnimating = false }
    }
}

// MARK: - Слой AVPlayer

final class PlayerSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    var onWindowChange: ((Bool) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindowChange?(window != nil)
    }
}

/// Видео-стикер или превью кружка в пузыре: без контролов, без звука,
/// цикл или один проход; ставится на паузу вне экрана.
struct LoopingVideoView: UIViewRepresentable {
    let url: URL
    let cookies: [HTTPCookie]
    var loop: Bool = true
    var muted: Bool = true
    var gravity: AVLayerVideoGravity = .resizeAspectFill

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerSurfaceView {
        let view = PlayerSurfaceView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = gravity
        context.coordinator.configure(view: view, url: url, cookies: cookies,
                                      loop: loop, muted: muted, gravity: gravity)
        return view
    }

    func updateUIView(_ uiView: PlayerSurfaceView, context: Context) {
        context.coordinator.configure(view: uiView, url: url, cookies: cookies,
                                      loop: loop, muted: muted, gravity: gravity)
    }

    static func dismantleUIView(_ uiView: PlayerSurfaceView, coordinator: Coordinator) {
        coordinator.cleanup()
    }

    final class Coordinator {
        private var player: AVPlayer?
        private var looper: AVPlayerLooper?
        private var loadedURL: URL?
        private var loadedLoop = true
        private var loadedMuted = true
        private var loadedGravity: AVLayerVideoGravity = .resizeAspectFill
        private var finished = false
        private var endObserver: NSObjectProtocol?

        func configure(view: PlayerSurfaceView, url: URL, cookies: [HTTPCookie],
                       loop: Bool, muted: Bool, gravity: AVLayerVideoGravity) {
            if loadedURL == url {
                player?.isMuted = muted
                view.playerLayer.videoGravity = gravity
                return
            }
            cleanup()
            loadedURL = url
            loadedLoop = loop
            loadedMuted = muted
            loadedGravity = gravity
            finished = false
            let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: cookies])
            let item = AVPlayerItem(asset: asset)
            if loop {
                let q = AVQueuePlayer()
                looper = AVPlayerLooper(player: q, templateItem: item)
                player = q
            } else {
                let p = AVPlayer(playerItem: item)
                player = p
                endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
                ) { [weak self] _ in
                    self?.finished = true
                }
            }
            player?.isMuted = muted
            player?.actionAtItemEnd = .pause
            view.playerLayer.player = player
            view.playerLayer.videoGravity = gravity
            view.onWindowChange = { [weak self] visible in
                guard let self = self else { return }
                if visible {
                    if self.loadedLoop || !self.finished { self.player?.play() }
                } else {
                    self.player?.pause()
                }
            }
            player?.play()
        }

        func cleanup() {
            player?.pause()
            if let e = endObserver { NotificationCenter.default.removeObserver(e) }
            endObserver = nil
            looper?.disableLooping()
            looper = nil
            player = nil
            loadedURL = nil
        }
    }
}

// MARK: - Зум фото (щипок, двойной тап, колесико/трекпад)

struct ZoomableScrollView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.display(image: image)
        return view
    }

    func updateUIView(_ uiView: ZoomScrollView, context: Context) {
        if uiView.currentImage !== image {
            uiView.display(image: image)
        }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let imageView = UIImageView()
    private var wheelPan: UIPanGestureRecognizer?
    private(set) var currentImage: UIImage?

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 5
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        backgroundColor = .clear
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleWheel(_:)))
        pan.allowedScrollTypesMask = [.continuous, .discrete]
        pan.delegate = self
        addGestureRecognizer(pan)
        wheelPan = pan
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(image: UIImage) {
        currentImage = image
        imageView.image = image
        zoomScale = 1
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale <= minimumZoomScale + 0.001 {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let w = max(contentSize.width, bounds.width)
        let h = max(contentSize.height, bounds.height)
        contentSize = CGSize(width: w, height: h)
    }

    @objc private func handleDoubleTap(_ g: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = g.location(in: imageView)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }

    @objc private func handleWheel(_ g: UIPanGestureRecognizer) {
        // События колесика/трекпада приходят без касаний (numberOfTouches == 0);
        // обычные touch-паны (скролл увеличенного фото) обрабатывает UIScrollView.
        guard g.numberOfTouches == 0, g.state == .changed else { return }
        let t = g.translation(in: self)
        let next = min(maximumZoomScale, max(minimumZoomScale, zoomScale - t.y * 0.01))
        zoomScale = next
        if zoomScale <= minimumZoomScale + 0.001 {
            imageView.frame = bounds
            contentSize = bounds.size
        }
        g.setTranslation(.zero, in: self)
    }

    override func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                                    shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === wheelPan || other === wheelPan { return true }
        return false
    }
}

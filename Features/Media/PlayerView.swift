import SwiftUI
import AVFoundation

/// Модель внутреннего плеера (AVPlayer + собственные контролы).
final class PlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published var isPlaying = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var rate: Float = 1
    @Published var failed: String?
    @Published var ready = false
    @Published var isSeeking = false

    private var timeObserver: Any?
    private var statusObs: NSKeyValueObservation?
    private var timeObs: NSKeyValueObservation?
    private var endObs: NSObjectProtocol?
    private var loadedURL: URL?
    private var loop = false

    func load(url: URL, cookies: [HTTPCookie], loop: Bool = false) {
        if loadedURL == url { return }
        cleanup()
        loadedURL = url
        self.loop = loop
        failed = nil
        ready = false
        position = 0
        duration = 0
        let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: cookies])
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = loop ? .none : .pause
        player.defaultRate = rate

        statusObs = item.observe(\.status, options: [.new, .initial]) { [weak self] it, _ in
            let st = it.status
            let dur = it.duration.seconds
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch st {
                case .readyToPlay:
                    self.ready = true
                    if dur.isFinite && dur > 0 { self.duration = dur }
                case .failed:
                    self.failed = "Не удалось воспроизвести файл"
                default:
                    break
                }
            }
        }
        timeObs = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            let playing = p.timeControlStatus == .playing
            DispatchQueue.main.async { self?.isPlaying = playing }
        }
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            guard let self = self, !self.isSeeking else { return }
            let s = t.seconds
            if s.isFinite { self.position = max(0, s) }
            let d = self.player.currentItem?.duration.seconds ?? 0
            if d.isFinite && d > 0 { self.duration = d }
        }
        endObs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            if self.loop {
                self.player.seek(to: .zero)
                self.player.play()
            } else {
                self.isPlaying = false
                self.position = self.duration
            }
        }
        player.play()
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
        } else {
            if duration > 0 && position >= duration - 0.08 {
                player.seek(to: .zero)
                position = 0
            }
            player.play()
        }
    }

    func seek(to seconds: Double) {
        let target = min(max(0, seconds), duration > 0 ? duration : max(0, seconds))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { _ in }
        position = target
    }

    func skip(by delta: Double) {
        seek(to: position + delta)
    }

    func setRate(_ r: Float) {
        rate = r
        player.defaultRate = r
        if isPlaying { player.rate = r }
    }

    func cleanup() {
        if let o = timeObserver { player.removeTimeObserver(o) }
        timeObserver = nil
        statusObs?.invalidate()
        statusObs = nil
        timeObs?.invalidate()
        timeObs = nil
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
        endObs = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        loadedURL = nil
        ready = false
        isPlaying = false
    }
}

/// Внутренний видеоплеер (и аудиоплеер) с собственными контролами:
/// play/pause, перемотка ±10 c, слайдер, время, скорость, «На весь экран».
struct VideoPlayerView: View {
    let attachment: Attachment
    let url: URL
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState
    @StateObject private var model = PlayerModel()
    @State private var seeking = false
    @State private var seekValue: Double = 0
    @State private var controlsVisible = true
    @State private var filled = false

    private let speeds: [Float] = [0.5, 1.0, 1.25, 1.5, 2.0]
    private var isAudio: Bool { attachment.mime.hasPrefix("audio/") }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if isAudio {
                VStack(spacing: 14) {
                    Image(systemName: "music.note")
                        .font(.system(size: 60, weight: .semibold))
                        .foregroundColor(.white)
                    Text(attachment.name)
                        .font(appFont(app.appearance.font, size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Text(fmtSize(attachment.size))
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(.white.opacity(0.7))
                }
            } else {
                PlayerSurface(player: model.player, gravity: filled ? .resizeAspectFill : .resizeAspect)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.15)) { controlsVisible.toggle() }
                    }
            }
            if controlsVisible { controls }
            if !model.ready && model.failed == nil && !isAudio {
                ProgressView().tint(.white).scaleEffect(1.2)
            }
            if let f = model.failed {
                Text(f)
                    .font(appFont(app.appearance.font, size: 14))
                    .foregroundColor(.white)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.65)))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            model.load(url: url, cookies: app.api.jar.avCookies(), loop: false)
            model.player.isMuted = false
        }
        .onDisappear { model.cleanup() }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 40, tint: .white,
                                background: Color.black.opacity(0.45)) {
                    model.cleanup()
                    onDismiss()
                }
                Text(attachment.name)
                    .font(appFont(app.appearance.font, size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            Spacer()
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(formatMediaTime(seeking ? seekValue : model.position))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 46, alignment: .trailing)
                    Slider(value: sliderBinding, in: 0...max(model.duration, 0.1), onEditingChanged: { editing in
                        if editing {
                            if !seeking { seekValue = model.position }
                            seeking = true
                        } else {
                            model.seek(to: seekValue)
                            seeking = false
                        }
                    })
                    .tint(app.palette.accent)
                    Text(formatMediaTime(model.duration))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 46, alignment: .leading)
                }
                HStack(spacing: 26) {
                    controlButton("gobackward.10", "Назад на 10 секунд") { model.skip(by: -10) }
                    controlButton(model.isPlaying ? "pause.fill" : "play.fill",
                                  model.isPlaying ? "Пауза" : "Воспроизвести", big: true) {
                        model.togglePlay()
                    }
                    controlButton("goforward.10", "Вперёд на 10 секунд") { model.skip(by: 10) }
                }
                HStack(spacing: 8) {
                    ForEach(speeds, id: \.self) { s in
                        Button {
                            model.setRate(s)
                        } label: {
                            Text(speedLabel(s))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(model.rate == s ? .black : .white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(model.rate == s ? Color.white : Color.white.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Скорость \(speedLabel(s))"))
                    }
                    Spacer(minLength: 4)
                    if !isAudio {
                        Button {
                            filled.toggle()
                        } label: {
                            Label(filled ? "Вписать" : "На весь экран",
                                  systemImage: filled ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .background(
                LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.72)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: {
                let upper = max(model.duration, 0.1)
                let v = seeking ? seekValue : model.position
                return min(max(v, 0), upper)
            },
            set: { v in
                seekValue = v
                seeking = true
            }
        )
    }

    private func speedLabel(_ s: Float) -> String {
        if s == floor(s) { return "\(Int(s))×" }
        return "\(s)×"
    }

    private func controlButton(_ name: String, _ label: String, big: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: big ? 26 : 20, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: big ? 58 : 44, height: big ? 58 : 44)
                .background(Circle().fill(big ? app.palette.accent : Color.black.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

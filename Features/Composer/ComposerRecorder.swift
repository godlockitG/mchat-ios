import Foundation
import CoreGraphics
import AVFoundation

enum RecMode {
    case voice
    case video
}

/// Логика записи голосовых и видеосообщений-«кружков» (паритет с ChatScreen.kt 3.2):
/// короткое нажатие на микрофон переключает режим «голосовое ↔ кружок»;
/// удержание (~220 мс) начинает запись; вверх — зафиксировать; влево — отмена;
/// после фиксации запись идёт до нажатия «Отправить»/«Отмена».
final class ComposerRecorder: ObservableObject {
    @Published var mode: RecMode = .voice
    @Published var isRecording = false
    @Published var isLocked = false
    @Published var isCancelling = false
    @Published var seconds = 0
    /// Превью камеры во время записи кружка и текущая камера (для кнопки переворота).
    @Published private(set) var previewLayer: AVCaptureVideoPreviewLayer?
    @Published private(set) var cameraIsFront = true

    /// Кнопка переворота камеры на превью кружка.
    func switchCamera() {
        guard let vr = video else { return }
        vr.switchCamera()
        cameraIsFront.toggle()
    }

    /// Готовый файл записи (voice-*.m4a / circle-*.mp4).
    var onFinished: ((PickedFile) -> Void)?
    /// Текст ошибки для пользователя.
    var onError: ((String) -> Void)?
    /// Сообщение о смене режима.
    var onModeChanged: ((RecMode) -> Void)?

    private var voice: VoiceRecorder?
    private var video: VideoNoteRecorder?
    private var recordFile: URL?
    private var recordKind: RecMode = .voice
    private var holdActive = false
    private var holdTriggeredPermission = false
    private var gestureActive = false
    private var holdTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?

    // MARK: Разрешения заранее

    func requestProactivePermissions() {
        if PermissionManager.micStatus() == .undetermined {
            Task { _ = await PermissionManager.requestMic() }
        }
    }

    // MARK: Жест кнопки записи

    func beginHold() {
        guard !isRecording else { return }
        gestureActive = true
        holdActive = true
        holdTriggeredPermission = false
        holdTask?.cancel()
        holdTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 220_000_000)
            if Task.isCancelled { return }
            await MainActor.run { self?.holdTimerFired() }
        }
    }

    /// translation: смещение пальца от точки нажатия (y < 0 — вверх, x < 0 — влево).
    func updateDrag(translation: CGSize) {
        guard isRecording, !isLocked else { return }
        let dx = translation.width
        let dy = translation.height
        if !isLocked && dy < -90 && abs(dy) > abs(dx) {
            isLocked = true
            isCancelling = false
        } else if !isLocked {
            if dx < -80 && abs(dx) >= abs(dy) {
                isCancelling = true
            } else if isCancelling && dx > -40 {
                isCancelling = false
            }
        }
    }

    func endHold() {
        guard gestureActive else { return }
        gestureActive = false
        holdActive = false
        holdTask?.cancel()
        holdTask = nil
        if isRecording {
            if isLocked {
                // Запись зафиксирована: отпускание пальца её не останавливает.
                return
            }
            if isCancelling {
                cancel()
            } else {
                finish(send: true)
            }
            return
        }
        if !holdTriggeredPermission {
            let next: RecMode = (mode == .voice) ? .video : .voice
            mode = next
            if next == .video && PermissionManager.cameraStatus() == .notDetermined {
                Task { _ = await PermissionManager.requestCamera() }
            }
            onModeChanged?(next)
        }
        holdTriggeredPermission = false
    }

    /// Кнопки «Отмена»/«Отправить» в зафиксированном режиме.
    func cancelLocked() { cancel() }
    func sendLocked() {
        guard isRecording && isLocked else { return }
        finish(send: true)
    }

    // MARK: Внутренняя логика

    private func holdTimerFired() {
        guard holdActive, !isRecording else { return }
        startWithPermissions()
    }

    private func startWithPermissions() {
        let chosen = mode
        let needMicPrompt = PermissionManager.micStatus() == .undetermined
        let needCamPrompt = chosen == .video && PermissionManager.cameraStatus() == .notDetermined
        if needMicPrompt || needCamPrompt {
            holdTriggeredPermission = true
        }
        Task { [weak self] in
            let micOK = await PermissionManager.requestMic()
            if !micOK {
                await MainActor.run {
                    guard let self = self else { return }
                    self.holdTriggeredPermission = true
                    self.holdActive = false
                    self.onError?("Нужно разрешение на микрофон. Включите его в Настройках iOS → «Мы Chat».")
                }
                return
            }
            if chosen == .video {
                let camOK = await PermissionManager.requestCamera()
                if !camOK {
                    await MainActor.run {
                        guard let self = self else { return }
                        self.holdTriggeredPermission = true
                        self.holdActive = false
                        self.onError?("Нужно разрешение на камеру. Включите его в Настройках iOS → «Мы Chat».")
                    }
                    return
                }
            }
            await MainActor.run {
                guard let self = self else { return }
                if self.holdActive && !self.isRecording {
                    self.holdActive = false
                    self.isLocked = false
                    self.isCancelling = false
                    self.startRecording(chosen)
                } else if !self.isRecording {
                    // Системный диалог разрешения прервал касание — запись начнётся при следующем удержании.
                    self.holdTriggeredPermission = true
                    self.onModeChanged?(chosen)
                    self.onError?("Разрешение получено — удерживайте кнопку для записи")
                }
            }
        }
    }

    private func startRecording(_ kind: RecMode) {
        if kind == .video {
            startVideo()
            return
        }
        do {
            let rec = VoiceRecorder()
            try rec.start()
            voice = rec
            recordKind = .voice
            recordFile = rec.url
            isRecording = true
            startTimer()
        } catch {
            voice = nil
            recordFile = nil
            isRecording = false
            onError?("Не удалось начать запись: \(userMessage(error))")
        }
    }

    private func startVideo() {
        let rec = VideoNoteRecorder()
        video = rec
        recordKind = .video
        recordFile = nil
        previewLayer = rec.previewLayer
        cameraIsFront = true
        isRecording = true
        startTimer()
        rec.start { [weak self, weak rec] result in
            guard case .failure(let error) = result else { return }
            guard let self = self, let rec = rec, self.video === rec, self.isRecording, self.recordKind == .video else { return }
            self.stopTimer()
            self.video = nil
            self.previewLayer = nil
            self.isRecording = false
            self.isLocked = false
            self.isCancelling = false
            self.recordFile = nil
            self.seconds = 0
            self.onError?("Не удалось начать видеозапись: \(userMessage(error))")
        }
    }

    private func startTimer() {
        seconds = 0
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                await MainActor.run {
                    guard let self = self, self.isRecording else { return }
                    self.seconds += 1
                }
            }
        }
    }

    private func stopTimer() {
        timerTask?.cancel()
        timerTask = nil
    }

    func cancel() {
        stopTimer()
        previewLayer = nil
        isRecording = false
        isLocked = false
        isCancelling = false
        holdActive = false
        let vr = video
        video = nil
        vr?.cancel()
        voice?.cancel()
        voice = nil
        if let f = recordFile { try? FileManager.default.removeItem(at: f) }
        recordFile = nil
        seconds = 0
    }

    /// Полная очистка при уходе с экрана.
    func reset() {
        holdTask?.cancel()
        holdTask = nil
        gestureActive = false
        cancel()
    }

    private func finish(send: Bool) {
        stopTimer()
        previewLayer = nil
        isRecording = false
        isLocked = false
        isCancelling = false
        let kind = recordKind
        let vr = video
        video = nil
        let ar = voice
        voice = nil

        if kind == .video {
            guard let vr = vr else { return }
            if !send {
                vr.cancel()
                recordFile = nil
                seconds = 0
                return
            }
            seconds = 0
            vr.finish { [weak self] url in
                guard let self = self else { return }
                self.recordFile = nil
                guard let url = url,
                      let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                      let size = (attrs[.size] as? NSNumber)?.intValue, size > 0 else {
                    self.onError?("Слишком короткая запись")
                    return
                }
                self.onFinished?(PickedFile(name: url.lastPathComponent, mime: "video/mp4", url: url))
            }
            return
        }

        guard let rec = ar else { return }
        if !send {
            rec.cancel()
            recordFile = nil
            seconds = 0
            return
        }
        let elapsed = seconds
        seconds = 0
        guard let raw = rec.stop() else {
            recordFile = nil
            return
        }
        recordFile = nil
        let size = ((try? FileManager.default.attributesOfItem(atPath: raw.path))?[.size] as? NSNumber)?.intValue ?? 0
        // Слишком короткая запись (< ~0.4 c).
        if size < 1500 && elapsed == 0 {
            try? FileManager.default.removeItem(at: raw)
            onError?("Слишком короткая запись")
            return
        }
        let dest = raw.deletingLastPathComponent().appendingPathComponent(voiceFileName())
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: raw, to: dest)
        } catch {
            onError?("Не удалось сохранить запись")
            return
        }
        onFinished?(PickedFile(name: dest.lastPathComponent, mime: "audio/mp4", url: dest))
    }
}

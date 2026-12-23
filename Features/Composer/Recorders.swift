import Foundation
import AVFoundation
import UIKit

enum RecorderError: LocalizedError {
    case startFailed(String)
    case cameraUnavailable
    case setupFailed(String)

    var errorDescription: String? {
        switch self {
        case .startFailed(let m): return m
        case .cameraUnavailable: return "Камера не найдена"
        case .setupFailed(let m): return m
        }
    }
}

/// Разрешения микрофона/камеры (запрашиваются заранее и при удержании кнопки записи).
enum PermissionManager {
    static func micStatus() -> AVAudioSession.RecordPermission {
        AVAudioSession.sharedInstance().recordPermission
    }

    static func micGranted() -> Bool { micStatus() == .granted }
    static func micDenied() -> Bool { micStatus() == .denied }

    static func requestMic() async -> Bool {
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { cont in
                session.requestRecordPermission { granted in
                    cont.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    static func cameraStatus() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    static func cameraGranted() -> Bool { cameraStatus() == .authorized }
    static func cameraDenied() -> Bool {
        let s = cameraStatus()
        return s == .denied || s == .restricted
    }

    static func requestCamera() async -> Bool {
        switch cameraStatus() {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { cont in
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    cont.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }
}

/// Запись голосового сообщения (AVAudioRecorder → m4a/AAC, как voice-*.m4a).
final class VoiceRecorder {
    private var recorder: AVAudioRecorder?
    private(set) var url: URL?

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mchat-voice", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("rec-\(nowMillis()).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            AVEncoderBitRateKey: 64000
        ]
        let rec = try AVAudioRecorder(url: file, settings: settings)
        rec.prepareToRecord()
        guard rec.record() else {
            throw RecorderError.startFailed("Не удалось начать запись")
        }
        recorder = rec
        url = file
    }

    /// Останавливает запись; возвращает файл (nil, если запись не велась).
    func stop() -> URL? {
        guard let rec = recorder else { return nil }
        rec.stop()
        recorder = nil
        let out = url
        url = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return out
    }

    func cancel() {
        if let rec = recorder {
            rec.stop()
            rec.deleteRecording()
        }
        recorder = nil
        if let u = url { try? FileManager.default.removeItem(at: u) }
        url = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Запись видеосообщения-«кружка»: AVCaptureSession (камера + микрофон)
/// + AVAssetWriter → MP4 (H.264/AAC), имя файла circle-<ts>.mp4.
/// Смена фронтальной/основной камеры доступна во время записи.
final class VideoNoteRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let previewLayer = AVCaptureVideoPreviewLayer()
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "ru.now28.mchat.videonote.session")
    private let writerQueue = DispatchQueue(label: "ru.now28.mchat.videonote.writer")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var cameraInput: AVCaptureDeviceInput?
    private var cameraPosition: AVCaptureDevice.Position = .front
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var outputURL: URL?
    private var sessionStarted = false
    private var recording = false
    private var cancelled = false

    override init() {
        super.init()
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
    }

    /// Переключение камеры во время записи (фронтальная ↔ основная).
    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self, self.session.isRunning else { return }
            let target: AVCaptureDevice.Position = self.cameraPosition == .front ? .back : .front
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: target)
                ?? AVCaptureDevice.default(for: .video),
                let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            let oldInput = self.cameraInput
            self.session.beginConfiguration()
            if let oldInput = oldInput { self.session.removeInput(oldInput) }
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.cameraInput = newInput
                self.cameraPosition = target
                self.applyConnections()
                self.session.commitConfiguration()
                let mirrored = target == .front
                DispatchQueue.main.async {
                    if let c = self.previewLayer.connection {
                        if c.isVideoOrientationSupported { c.videoOrientation = .portrait }
                        if c.isVideoMirroringSupported { c.isVideoMirrored = mirrored }
                    }
                }
            } else {
                if let oldInput = oldInput { self.session.addInput(oldInput) }
                self.session.commitConfiguration()
            }
        }
    }

    private func applyConnections() {
        if let conn = videoOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported { conn.videoOrientation = .portrait }
            if conn.isVideoMirroringSupported { conn.isVideoMirrored = cameraPosition == .front }
        }
        if let c = previewLayer.connection {
            if c.isVideoOrientationSupported { c.videoOrientation = .portrait }
            if c.isVideoMirroringSupported { c.isVideoMirrored = cameraPosition == .front }
        }
    }

    /// Запуск записи. completion вызывается на главном потоке.
    func start(completion: @escaping (Result<Void, Error>) -> Void) {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("mchat-video", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(videoNoteFileName())
        if fm.fileExists(atPath: url.path) { try? fm.removeItem(at: url) }
        outputURL = url
        cancelled = false
        recording = true
        sessionStarted = false
        writer = nil
        videoInput = nil
        audioInput = nil

        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                try self.configureSession()
                self.session.startRunning()
                DispatchQueue.main.async { completion(.success(())) }
            } catch {
                self.session.stopRunning()
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    private func configureSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker])
        try? audioSession.setActive(true)
        session.beginConfiguration()
        session.sessionPreset = .medium
        if session.inputs.isEmpty {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: cameraPosition)
                ?? AVCaptureDevice.default(for: .video) else {
                session.commitConfiguration()
                throw RecorderError.cameraUnavailable
            }
            cameraPosition = device.position
            let videoIn = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(videoIn) else {
                session.commitConfiguration()
                throw RecorderError.setupFailed("Не удалось добавить камеру")
            }
            session.addInput(videoIn)
            cameraInput = videoIn
            if let mic = AVCaptureDevice.default(for: .audio),
               let audioIn = try? AVCaptureDeviceInput(device: mic),
               session.canAddInput(audioIn) {
                session.addInput(audioIn)
            }
        }
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        videoOutput.setSampleBufferDelegate(self, queue: writerQueue)
        guard session.canAddOutput(videoOutput) else {
            session.commitConfiguration()
            throw RecorderError.setupFailed("Не удалось добавить видео-выход")
        }
        session.addOutput(videoOutput)
        audioOutput.setSampleBufferDelegate(self, queue: writerQueue)
        if session.canAddOutput(audioOutput) {
            session.addOutput(audioOutput)
        }
        applyConnections()
        session.commitConfiguration()
    }

    /// Останавливает запись; completion получает URL готового mp4 (или nil при ошибке/отмене).
    func finish(completion: @escaping (URL?) -> Void) {
        let url = outputURL
        recording = false
        sessionQueue.async { [weak self] in self?.session.stopRunning() }
        writerQueue.async { [weak self] in
            guard let self = self else { return }
            guard let w = self.writer, w.status == .writing, self.sessionStarted else {
                self.writer = nil
                self.videoInput = nil
                self.audioInput = nil
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self.videoInput?.markAsFinished()
            self.audioInput?.markAsFinished()
            let wasCancelled = self.cancelled
            w.finishWriting {
                let ok = w.status == .completed && !wasCancelled
                if !ok, let u = url { try? FileManager.default.removeItem(at: u) }
                self.writer = nil
                self.videoInput = nil
                self.audioInput = nil
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                DispatchQueue.main.async { completion(ok ? url : nil) }
            }
        }
    }

    func cancel() {
        cancelled = true
        recording = false
        sessionQueue.async { [weak self] in self?.session.stopRunning() }
        writerQueue.async { [weak self] in
            guard let self = self else { return }
            if let w = self.writer {
                if w.status == .writing { w.cancelWriting() }
                self.writer = nil
                self.videoInput = nil
                self.audioInput = nil
            }
            if let u = self.outputURL { try? FileManager.default.removeItem(at: u) }
            self.outputURL = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: AVCaptureVideoDataOutputSampleBufferDelegate / AVCaptureAudioDataOutputSampleBufferDelegate

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard recording, !cancelled else { return }
        if output === videoOutput {
            handleVideo(sampleBuffer)
        } else if output === audioOutput {
            handleAudio(sampleBuffer)
        }
    }

    private func handleVideo(_ sample: CMSampleBuffer) {
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        if writer == nil {
            startWriter(for: sample)
        }
        guard let w = writer, let input = videoInput, w.status == .writing else { return }
        if !sessionStarted {
            w.startSession(atSourceTime: pts)
            sessionStarted = true
        }
        if input.isReadyForMoreMediaData {
            input.append(sample)
        }
    }

    private func handleAudio(_ sample: CMSampleBuffer) {
        guard sessionStarted, let w = writer, let input = audioInput, w.status == .writing else { return }
        if input.isReadyForMoreMediaData {
            input.append(sample)
        }
    }

    private func startWriter(for sample: CMSampleBuffer) {
        guard let url = outputURL,
              let format = CMSampleBufferGetFormatDescription(sample) else { return }
        let dims = CMVideoFormatDescriptionGetDimensions(format)
        let width = max(2, Int(dims.width) / 2 * 2)
        let height = max(2, Int(dims.height) / 2 * 2)
        do {
            let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: 600_000,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264BaselineAutoLevel
                ]
            ]
            let vin = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            vin.expectsMediaDataInRealTime = true
            guard w.canAdd(vin) else { return }
            w.add(vin)

            let audioSettings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64000
            ]
            let ain = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            ain.expectsMediaDataInRealTime = true
            let hasAudio = w.canAdd(ain)
            if hasAudio { w.add(ain) }
            guard w.startWriting() else { return }
            writer = w
            videoInput = vin
            audioInput = hasAudio ? ain : nil
        } catch {
            writer = nil
        }
    }
}

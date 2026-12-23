import SwiftUI
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers

struct ComposerView: View {
    let chatId: Int
    @Binding var replyTo: Message?
    let onSend: (String, Int?, [PickedFile]) async throws -> Void
    let onOpenPoll: () -> Void
    let onToggleStickers: () -> Void
    @Binding var toast: String?
    @EnvironmentObject private var app: AppState
    @StateObject private var recorder = ComposerRecorder()

    @State private var input = ""
    @State private var picked: [PickedFile] = []
    @State private var sending = false
    @State private var lastTypingAt = Date.distantPast
    @State private var showAttachDialog = false
    @State private var showPhotoPicker = false
    @State private var showFileImporter = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var dragActive = false
    @FocusState private var inputFocused: Bool

    private var hasPayload: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !picked.isEmpty
    }

    private var iconName: String {
        if recorder.isRecording { return "stop.fill" }
        if hasPayload { return "arrow.up" }
        return recorder.mode == .video ? "video.fill" : "mic.fill"
    }

    private var iconLabel: String {
        if recorder.isRecording { return "Остановить запись" }
        if hasPayload { return "Отправить" }
        return recorder.mode == .video ? "Видеосообщение" : "Голосовое сообщение"
    }

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            if let r = replyTo { replyBar(r, p) }
            if !picked.isEmpty { pickedStrip(p) }
            if recorder.isRecording && recorder.mode == .video, let layer = recorder.previewLayer {
                videoNotePreview(layer, p)
            }
            if recorder.isRecording { recordingBar(p) }
            if p.isAero {
                Rectangle().fill(Color(hex: 0xE4F9C7)).frame(height: 2)
            }
            composerRow(p)
        }
        .background(
            LinearGradient(colors: p.composerBackground, startPoint: .top, endPoint: .bottom)
        )
        .onAppear {
            recorder.onFinished = { pf in sendRecording(pf) }
            recorder.onError = { msg in toast = msg }
            recorder.onModeChanged = { mode in
                toast = mode == .video
                    ? "Режим: видеосообщение — удерживайте для записи"
                    : "Режим: голосовое сообщение — удерживайте для записи"
            }
            recorder.requestProactivePermissions()
        }
        .onDisappear { recorder.reset() }
        .confirmationDialog("Прикрепить файл", isPresented: $showAttachDialog, titleVisibility: .visible) {
            Button("Фото и видео") { showPhotoPicker = true }
            Button("Документ") { showFileImporter = true }
            Button("Отмена", role: .cancel) {}
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItems,
                      maxSelectionCount: 10, matching: .any(of: [.images, .videos]))
        .onChange(of: photoItems) { items in
            guard !items.isEmpty else { return }
            Task { await importPhotos(items) }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            handleFiles(result)
        }
    }

    // MARK: - Ответ и превью вложений

    private func replyBar(_ r: Message, _ p: Palette) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(p.accent).frame(width: 3, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.displayName)
                    .font(appFont(app.appearance.font, size: 12, weight: .semibold))
                    .foregroundColor(p.accent)
                    .lineLimit(1)
                Text(r.text.isEmpty ? "Вложение" : r.text)
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            RoundIconButton(systemName: "xmark", label: "Отменить ответ", size: 34) {
                replyTo = nil
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(p.panel)
    }

    private func pickedStrip(_ p: Palette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(picked) { f in
                    ZStack(alignment: .topTrailing) {
                        Group {
                            if f.isImage {
                                LocalImageThumb(file: f).frame(width: 86, height: 90).clipped()
                            } else {
                                VStack(spacing: 4) {
                                    Image(systemName: f.isVideo ? "film.fill" : (f.isAudio ? "mic.fill" : "doc.fill"))
                                        .font(.system(size: 26))
                                        .foregroundColor(p.accent)
                                    Text(f.name)
                                        .font(.system(size: 9))
                                        .foregroundColor(p.muted)
                                        .lineLimit(1)
                                        .padding(.horizontal, 3)
                                }
                                .frame(width: 86, height: 90)
                            }
                        }
                        .background(p.panel2)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(p.line, lineWidth: 1)
                        )

                        Button {
                            picked.removeAll { $0.id == f.id }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(Color.black.opacity(0.65)))
                        }
                        .buttonStyle(.plain)
                        .padding(3)
                        .accessibilityLabel(Text("Убрать \(f.name)"))
                    }
                    .frame(width: 92, height: 96)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.panel2))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.line, lineWidth: 1))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(p.composerBottom.opacity(0.6))
    }

    // MARK: - Панель записи

    /// Кружок-превью: показывает, что снимает камера, с кнопкой переворота камеры.
    private func videoNotePreview(_ layer: AVCaptureVideoPreviewLayer, _ p: Palette) -> some View {
        ZStack(alignment: .bottomTrailing) {
            CameraPreviewView(layer: layer)
                .frame(width: 200, height: 200)
                .clipShape(Circle())
                .overlay(Circle().stroke(recorder.isCancelling ? Color.gray : p.accent, lineWidth: 3))
            Button {
                recorder.switchCamera()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.black.opacity(0.65)))
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .offset(x: 2, y: 2)
            .accessibilityLabel(Text("Перевернуть камеру"))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func recordingBar(_ p: Palette) -> some View {
        let textColor = p.isAero ? Color(hex: 0x083A15) : p.fg
        return VStack(spacing: 4) {
            HStack(spacing: 8) {
                Circle()
                    .fill(recorder.isCancelling ? Color.gray : p.danger)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(recTitle + "  " + recTimerText)
                        .font(appFont(app.appearance.font, size: 13, weight: .semibold))
                        .foregroundColor(textColor)
                    Text(recorder.isCancelling
                         ? "Отпустите, чтобы отменить запись"
                         : (recorder.isLocked
                            ? "Запись зафиксирована · нажмите «Отправить» или «Отмена»"
                            : "Отпустите — отправить · вверх — зафиксировать · влево — отменить"))
                        .font(appFont(app.appearance.font, size: 11))
                        .foregroundColor(recorder.isCancelling ? p.danger : p.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                if recorder.isLocked {
                    GhostButton(title: "Отмена") { recorder.cancelLocked() }
                    GhostButton(title: "Отправить") { recorder.sendLocked() }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(p.composerBottom.opacity(0.85))
    }

    private var recTimerText: String {
        String(format: "%d:%02d", recorder.seconds / 60, recorder.seconds % 60)
    }

    private var recTitle: String {
        recorder.mode == .video ? "Видеосообщение" : "Голосовое сообщение"
    }

    // MARK: - Строка ввода

    private func composerRow(_ p: Palette) -> some View {
        let menuTint = p.isAero ? Color(hex: 0x0B3D1A) : p.muted
        return HStack(alignment: .bottom, spacing: 6) {
            Menu {
                Button {
                    onOpenPoll()
                } label: {
                    Label("Опрос — создать голосование", systemImage: "chart.bar.doc.horizontal")
                }
                Button {
                    onToggleStickers()
                } label: {
                    Label("Стикеры и смайлики — эмодзи и свои наборы", systemImage: "face.smiling")
                }
                Button {
                    showAttachDialog = true
                } label: {
                    Label("Файл — фото, видео или документ", systemImage: "paperclip")
                }
            } label: {
                Image(systemName: "envelope")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(menuTint)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(p.isAero ? Color.white.opacity(0.30) : p.panel2.opacity(0.9)))
            }
            .accessibilityLabel(Text("Опрос, стикеры, файл"))

            TextField("", text: inputBinding, prompt: Text("Сообщение").foregroundColor(p.muted), axis: .vertical)
                .lineLimit(1...5)
                .font(appFont(app.appearance.font, size: 15))
                .foregroundColor(p.fg)
                .tint(p.accent)
                .textInputAutocapitalization(.sentences)
                .disabled(recorder.isRecording)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(p.inputBg.opacity(p.isAero ? 0.88 : 1))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(p.isAero ? Color.white.opacity(0.85) : (inputFocused ? p.accent : p.line),
                                lineWidth: inputFocused ? 1.5 : 1)
                )
                .accessibilityLabel(Text("Текст сообщения"))

            sendOrRecordButton(p)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }

    private func sendOrRecordButton(_ p: Palette) -> some View {
        let colors = recorder.isRecording
            ? [Color(hex: 0xE05C5C), Color(hex: 0xF87171)]
            : [p.accent, p.accent2]
        return ZStack {
            Circle()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 46, height: 46)
            if sending || importing {
                ProgressView().tint(p.onAccent)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(p.onAccent)
            }
        }
        .opacity(sending || recorder.isRecording || hasPayload ? 1 : 0.85)
        .contentShape(Circle())
        .gesture(recordGesture)
        .accessibilityLabel(Text(iconLabel))
        .accessibilityHint(Text(hasPayload ? "Отправляет сообщение" : "Короткое нажатие переключает голосовое/видео, удержание начинает запись"))
        .accessibilityAction(named: Text(hasPayload ? "Отправить" : "Начать запись")) {
            if hasPayload {
                doSend()
            } else if !recorder.isRecording && !sending {
                recorder.beginHold()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    recorder.updateDrag(translation: CGSize(width: 0, height: -120))
                    recorder.endHold()
                }
            }
        }
    }

    private var recordGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if sending || importing || hasPayload { return }
                if !dragActive {
                    dragActive = true
                    recorder.beginHold()
                }
                recorder.updateDrag(translation: value.translation)
            }
            .onEnded { _ in
                if sending || importing {
                    dragActive = false
                    return
                }
                if hasPayload {
                    dragActive = false
                    doSend()
                    return
                }
                if dragActive {
                    dragActive = false
                    recorder.endHold()
                }
            }
    }

    // MARK: - Ввод и отправка

    private var inputBinding: Binding<String> {
        Binding(
            get: { input },
            set: { value in
                let capped = String(value.prefix(4000))
                input = capitalizeMessageStart(capped)
                if !capped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let now = Date()
                    if now.timeIntervalSince(lastTypingAt) > 4 {
                        lastTypingAt = now
                        Task { await app.api.typing(chatId: chatId) }
                    }
                }
            }
        )
    }

    private func doSend() {
        guard !sending, !recorder.isRecording else { return }
        let text = capitalizeMessageStart(input.trimmingCharacters(in: .whitespacesAndNewlines))
        if text.isEmpty && picked.isEmpty { return }
        let files = picked
        let reply = replyTo
        input = ""
        picked = []
        replyTo = nil
        sending = true
        Task {
            do {
                try await onSend(text, reply?.id, files)
            } catch {
                if input.isEmpty { input = text }
                if picked.isEmpty { picked = files }
                if replyTo == nil { replyTo = reply }
                toast = "Не удалось отправить: \(userMessage(error))"
            }
            sending = false
        }
    }

    private func sendRecording(_ pf: PickedFile) {
        let reply = replyTo
        sending = true
        Task {
            do {
                try await onSend("", reply?.id, [pf])
                replyTo = nil
            } catch {
                toast = "Не удалось отправить запись: \(userMessage(error))"
            }
            sending = false
        }
    }

    // MARK: - Импорт вложений

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        importing = true
        let result = await MediaImport.fromPhotos(items)
        if !result.files.isEmpty { picked.append(contentsOf: result.files) }
        if result.failed > 0 {
            toast = result.files.isEmpty ? "Не удалось прочитать выбранные файлы" : "Не удалось прочитать часть файлов"
        }
        photoItems = []
        importing = false
    }

    private func handleFiles(_ result: Result<[URL], Error>) {
        importing = true
        switch result {
        case .success(let urls):
            let files = MediaImport.fromFileURLs(urls)
            if files.isEmpty {
                toast = "Не удалось прочитать файл"
            } else {
                picked.append(contentsOf: files)
            }
        case .failure:
            toast = "Не удалось открыть файл"
        }
        importing = false
    }
}

/// Слой превью AVCaptureVideoPreviewLayer внутри SwiftUI.
private struct CameraPreviewView: UIViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    final class HostView: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            layer.sublayers?.forEach { $0.frame = bounds }
        }
    }

    final class PreviewCoordinator {
        let layer: AVCaptureVideoPreviewLayer
        init(layer: AVCaptureVideoPreviewLayer) { self.layer = layer }
    }

    func makeCoordinator() -> PreviewCoordinator { PreviewCoordinator(layer: layer) }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.backgroundColor = .black
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        if layer.superlayer !== uiView.layer {
            uiView.layer.addSublayer(layer)
        }
        layer.frame = uiView.bounds
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: PreviewCoordinator) {
        if coordinator.layer.superlayer === uiView.layer {
            coordinator.layer.removeFromSuperlayer()
        }
    }
}

import SwiftUI

/// Вложения сообщения: фото, видео, кружки (circle-*), видео-стикеры, аудио, файлы.
struct MessageAttachmentsView: View {
    let m: Message
    let textColor: Color
    let onOpenAttachment: (Attachment) -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        if m.isVideoNote, let a = m.attachments.first {
            videoNote(a, p)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(m.attachments) { a in
                    attachmentRow(a, p)
                }
            }
        }
    }

    @ViewBuilder
    private func videoNote(_ a: Attachment, _ p: Palette) -> some View {
        ZStack {
            if let url = app.api.fileUrl(a.url) {
                LoopingVideoView(url: url, cookies: app.api.jar.avCookies(),
                                 loop: true, muted: true, gravity: .resizeAspectFill)
            } else {
                Color.black
            }
            Circle().stroke(p.accent, lineWidth: 2)
            Image(systemName: "play.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.black.opacity(0.45)))
        }
        .frame(width: 184, height: 184)
        .clipShape(Circle())
        .contentShape(Circle())
        .onTapGesture { onOpenAttachment(a) }
        .accessibilityLabel(Text("Видеосообщение"))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func attachmentRow(_ a: Attachment, _ p: Palette) -> some View {
        let url = app.api.fileUrl(a.url)
        if a.isImage {
            ZStack {
                if let url = url {
                    AnimatedWebImage(url: url, playOnce: m.sticker ? app.stickerPlayOnce : false, contentMode: .fit)
                } else {
                    Image(systemName: "photo").foregroundColor(textColor)
                }
            }
            .frame(width: m.sticker ? 150 : 220, height: m.sticker ? 150 : 240)
            .contentShape(Rectangle())
            .onTapGesture { onOpenAttachment(a) }
            .accessibilityLabel(Text(a.name))
            .accessibilityAddTraits(.isButton)
        } else if a.isVideo && m.sticker {
            ZStack {
                if let url = url {
                    LoopingVideoView(url: url, cookies: app.api.jar.avCookies(),
                                     loop: !app.stickerPlayOnce, muted: true, gravity: .resizeAspect)
                } else {
                    Color.black
                }
            }
            .frame(width: 150, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { onOpenAttachment(a) }
            .accessibilityLabel(Text("Видео-стикер"))
            .accessibilityAddTraits(.isButton)
        } else if a.isVideo {
            Button {
                onOpenAttachment(a)
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.5))
                        Image(systemName: "play.fill").foregroundColor(.white).font(.system(size: 20))
                    }
                    .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.name).font(appFont(app.appearance.font, size: 13)).foregroundColor(textColor).lineLimit(1)
                        Text("Видео · \(fmtSize(a.size))").font(appFont(app.appearance.font, size: 11))
                            .foregroundColor(p.bubbleFooterColor(mine: m.mine))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.32)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Button {
                onOpenAttachment(a)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: a.isAudio ? "waveform" : "doc.fill")
                        .font(.system(size: 18))
                        .foregroundColor(textColor)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.name).font(appFont(app.appearance.font, size: 13)).foregroundColor(textColor).lineLimit(1)
                        Text(fmtSize(a.size)).font(appFont(app.appearance.font, size: 11))
                            .foregroundColor(p.bubbleFooterColor(mine: m.mine))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: a.isAudio ? "play.circle.fill" : "arrow.down.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(textColor.opacity(0.85))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(p.isAero ? Color.white.opacity(0.45)
                              : (m.mine ? Color.black.opacity(0.14)
                                 : (p.theme == .light ? Color.black.opacity(0.04) : Color.white.opacity(0.06))))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(p.isAero ? Color.white.opacity(0.8) : p.line, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Опрос внутри сообщения: вопрос, варианты с процентами, голосование, «Завершить».
struct PollBlockView: View {
    let m: Message
    let myId: Int
    let canManage: Bool
    let onMessageUpdate: (Message) -> Void
    let onToast: (String) -> Void
    @EnvironmentObject private var app: AppState
    @State private var busy = false

    var body: some View {
        if let poll = m.poll {
            let p = app.palette
            let textColor = p.bubbleTextColor(mine: m.mine)
            let footerColor = p.bubbleFooterColor(mine: m.mine)
            VStack(alignment: .leading, spacing: 5) {
                Text(poll.question)
                    .font(appFont(app.appearance.font, size: 14, weight: .bold))
                    .foregroundColor(textColor)
                ForEach(poll.options) { o in
                    optionRow(o, poll: poll, p: p, textColor: textColor)
                }
                HStack(spacing: 4) {
                    Text(statusText(poll))
                        .font(appFont(app.appearance.font, size: 11))
                        .foregroundColor(footerColor)
                    Spacer(minLength: 4)
                    if !poll.closed && (poll.createdBy == myId || canManage) {
                        Button {
                            close(poll)
                        } label: {
                            Text("Завершить")
                                .font(appFont(app.appearance.font, size: 12, weight: .semibold))
                                .foregroundColor(p.accent)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
            }
        }
    }

    private func optionRow(_ o: PollOption, poll: Poll, p: Palette, textColor: Color) -> some View {
        let pct = poll.total > 0 ? Int(Double(o.votes) * 100.0 / Double(poll.total)) : 0
        let fraction = min(max(CGFloat(pct) / 100.0, 0), 1)
        return Button {
            vote(poll, o)
        } label: {
            ZStack(alignment: .leading) {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(p.accent.opacity(o.mine ? 0.38 : 0.2))
                        .frame(width: geo.size.width * fraction)
                }
                Text("\(o.text) — \(o.votes) (\(pct)%)")
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(textColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .lineLimit(2)
            }
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(p.isAero ? Color.white.opacity(0.55) : Color.white.opacity(p.theme == .light ? 0.6 : 0.09))
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(poll.closed || busy)
        .accessibilityLabel(Text("\(o.text), \(o.votes) голосов, \(pct)%"))
    }

    private func statusText(_ poll: Poll) -> String {
        var s = (poll.closed ? "Опрос завершён · " : "") + "Голосов: \(poll.total)"
        if poll.multiple { s += " · несколько ответов" }
        if poll.anonymous { s += " · анонимный" }
        return s
    }

    private func vote(_ poll: Poll, _ o: PollOption) {
        guard !busy, !poll.closed else { return }
        busy = true
        Task {
            do {
                let updated = try await app.api.votePoll(pollId: poll.id, optionIds: [o.id])
                onMessageUpdate(updated)
            } catch {
                onToast(userMessage(error))
            }
            busy = false
        }
    }

    private func close(_ poll: Poll) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let updated = try await app.api.closePoll(pollId: poll.id)
                onMessageUpdate(updated)
            } catch {
                onToast(userMessage(error))
            }
            busy = false
        }
    }
}

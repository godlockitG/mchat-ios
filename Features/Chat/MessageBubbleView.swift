import SwiftUI

/// Пузырь сообщения (паритет с MessageBubble.kt 3.2): текст, ответы, пересылка, реакции,
/// вложения/опросы (в MessageAttachmentsView.swift), кружки, стикеры, карточка набора.
/// Свайп влево — ответить, свайп вправо — меню сообщения (как в Android).
struct MessageBubbleView: View {
    let m: Message
    let isGroup: Bool
    let readUpto: Int
    let canManage: Bool
    let myId: Int
    let onLongPress: () -> Void
    let onReply: () -> Void
    let onOpenMenu: () -> Void
    let onOpenAttachment: (Attachment) -> Void
    let onOpenProfile: (Int) -> Void
    let onMessageUpdate: (Message) -> Void
    let onToast: (String) -> Void
    @EnvironmentObject private var app: AppState

    @State private var swipeOffset: CGFloat = 0
    @State private var dragMode = 0 // -1 влево, +1 вправо, 2 вертикально
    private let threshold: CGFloat = 56
    private let maxSwipe: CGFloat = 72

    var body: some View {
        let p = app.palette
        VStack(alignment: m.mine ? .trailing : .leading, spacing: 4) {
            bubble(p)
            if !m.reactions.isEmpty { reactionsRow(p) }
        }
        .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .offset(x: swipeOffset)
        .simultaneousGesture(swipeGesture)
    }

    private func bubbleShape(_ p: Palette) -> UnevenRoundedRectangle {
        let big = p.bubbleCorner
        let small = p.bubbleCornerSmall
        if m.mine {
            return UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: big,
                                          bottomTrailingRadius: small, topTrailingRadius: big, style: .continuous)
        }
        return UnevenRoundedRectangle(topLeadingRadius: big, bottomLeadingRadius: small,
                                      bottomTrailingRadius: big, topTrailingRadius: big, style: .continuous)
    }

    private func bubble(_ p: Palette) -> some View {
        let shape = bubbleShape(p)
        let plainMedia = m.isStickerMedia || m.isVideoNote
        let textColor = p.bubbleTextColor(mine: m.mine)
        let footerColor = p.bubbleFooterColor(mine: m.mine)
        return VStack(alignment: .leading, spacing: 4) {
            if isGroup && !m.mine {
                authorRow(p, textColor: textColor)
            }
            if m.poll != nil {
                PollBlockView(m: m, myId: myId, canManage: canManage,
                              onMessageUpdate: onMessageUpdate, onToast: onToast)
            }
            if !m.fwdFrom.isEmpty {
                Text("Переслано от \(m.fwdFrom)")
                    .font(appFont(app.appearance.font, size: 11.5))
                    .italic()
                    .foregroundColor(footerColor)
            }
            if let r = m.reply {
                replyBlock(r, p, textColor: textColor)
            }
            if !m.attachments.isEmpty {
                MessageAttachmentsView(m: m, textColor: textColor, onOpenAttachment: onOpenAttachment)
            }
            if !m.text.isEmpty {
                textView(p, textColor: textColor)
            }
            footerRow(p, footerColor: footerColor)
        }
        .padding(.horizontal, plainMedia ? 0 : 13)
        .padding(.vertical, plainMedia ? 0 : 9)
        .frame(maxWidth: plainMedia ? 290 : 310, alignment: .leading)
        .background(
            Group {
                if plainMedia {
                    Color.clear
                } else {
                    LinearGradient(colors: m.mine ? p.ownBubbleColors : p.inBubbleColors,
                                   startPoint: .top, endPoint: .bottom)
                }
            }
        )
        .clipShape(shape)
        .overlay(bubbleBorder(shape, plainMedia: plainMedia, p: p))
        .onLongPressGesture(minimumDuration: 0.45, perform: onLongPress)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func bubbleBorder(_ shape: UnevenRoundedRectangle, plainMedia: Bool, p: Palette) -> some View {
        if !plainMedia {
            let border = m.mine ? p.ownBorder : p.bubbleBorder
            if p.glow {
                shape.stroke(
                    LinearGradient(colors: [border, border.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            } else {
                shape.stroke(border, lineWidth: 1)
            }
        }
    }

    private func authorRow(_ p: Palette, textColor: Color) -> some View {
        HStack(spacing: 5) {
            AvatarView(uid: m.userId, name: m.displayName, size: 24, onTap: { onOpenProfile(m.userId) })
            Text(m.displayName)
                .font(appFont(app.appearance.font, size: 12, weight: .semibold))
                .foregroundColor(p.isAero ? Color(hex: 0x062F4A) : p.accent)
                .lineLimit(1)
                .onTapGesture { onOpenProfile(m.userId) }
        }
    }

    private func replyBlock(_ r: Reply, _ p: Palette, textColor: Color) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(m.mine && !p.isAero ? p.bubbleOutText.opacity(0.7) : p.accent)
                .frame(width: 3, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.author.isEmpty ? "Ответ" : r.author)
                    .font(appFont(app.appearance.font, size: 11.5, weight: .semibold))
                    .foregroundColor(m.mine && !p.isAero ? p.bubbleOutText : p.accent)
                    .lineLimit(1)
                Text(r.deleted ? "Сообщение удалено" : (r.text.isEmpty ? (r.hasAttachments ? "Вложение" : "") : r.text))
                    .font(appFont(app.appearance.font, size: 12.5))
                    .foregroundColor(textColor.opacity(0.82))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(p.isAero ? p.accent.opacity(0.12) : Color.black.opacity(m.mine ? 0.16 : 0.20))
        )
    }

    @ViewBuilder
    private func textView(_ p: Palette, textColor: Color) -> some View {
        if let token = stickerShareToken(from: m.text) {
            StickerShareCard(token: token, onToast: onToast)
        } else {
            Text(m.text)
                .font(appFont(app.appearance.font,
                              size: m.sticker && m.attachments.isEmpty ? 34 : CGFloat(app.appearance.textSize)))
                .foregroundColor(textColor)
                .lineSpacing(2)
        }
    }

    private func footerRow(_ p: Palette, footerColor: Color) -> some View {
        HStack(spacing: 3) {
            Spacer(minLength: 0)
            if !m.editedAt.isEmpty {
                Text("изм.")
                    .font(appFont(app.appearance.font, size: 10.5))
                    .foregroundColor(footerColor)
            }
            Text(fmtMessageTime(m.createdAt))
                .font(appFont(app.appearance.font, size: 10.5))
                .foregroundColor(footerColor)
            if m.mine {
                let read = m.id <= readUpto
                Image(systemName: read ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(read ? (p.isAero ? footerColor : p.ok) : footerColor.opacity(0.8))
                    .accessibilityLabel(Text(read ? "Прочитано" : "Доставлено"))
            }
        }
    }

    private func reactionsRow(_ p: Palette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(m.reactions, id: \.self) { r in
                    Button {
                        toggleReaction(r.emoji)
                    } label: {
                        Text("\(r.emoji) \(r.count)")
                            .font(appFont(app.appearance.font, size: 12))
                            .foregroundColor(p.fg)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(r.mine ? p.accent.opacity(0.18) : p.panel2.opacity(0.9)))
                            .overlay(Capsule().stroke(r.mine ? p.accent.opacity(0.6) : p.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Реакция \(r.emoji), \(r.count)"))
                }
            }
        }
        .frame(maxWidth: 300, alignment: m.mine ? .trailing : .leading)
    }

    private func toggleReaction(_ emoji: String) {
        Task {
            do {
                let reactions = try await app.api.react(id: m.id, emoji: emoji)
                var copy = m
                copy.reactions = reactions
                onMessageUpdate(copy)
            } catch {
                onToast(userMessage(error))
            }
        }
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                let w = v.translation.width
                let h = v.translation.height
                if dragMode == 0 {
                    if abs(w) < 6 && abs(h) < 6 { return }
                    if abs(w) > abs(h) * 1.5 {
                        dragMode = w < 0 ? -1 : 1
                    } else {
                        dragMode = 2
                    }
                }
                guard dragMode == -1 || dragMode == 1 else { return }
                swipeOffset = min(max(w, -maxSwipe), maxSwipe)
            }
            .onEnded { _ in
                let mode = dragMode
                let offset = swipeOffset
                withAnimation(.easeOut(duration: 0.15)) { swipeOffset = 0 }
                dragMode = 0
                if mode == -1 && offset <= -threshold {
                    onReply()
                } else if mode == 1 && offset >= threshold {
                    onOpenMenu()
                }
            }
    }
}

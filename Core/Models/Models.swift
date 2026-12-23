import Foundation

// MARK: - Пользователи и чаты

struct UserLite: Equatable, Hashable, Identifiable {
    let id: Int
    let username: String
    let displayName: String
}

struct Member: Equatable, Hashable, Identifiable {
    let id: Int
    let username: String
    let displayName: String
    let role: String
}

struct Chat: Identifiable, Equatable {
    let id: Int
    let type: String
    let title: String
    let channel: Bool
    let ownerId: Int
    let myRole: String
    let canManage: Bool
    let pinnedId: Int
    let inviteToken: String
    let bot: Bool
    let agent: Bool
    let muteUntil: Int
    var members: [Member]
    let lastText: String
    let lastUser: String
    let lastAt: String
    let unread: Int

    var isGroup: Bool { type == "group" }
    var isMutedNow: Bool { muteUntil > Int(Date().timeIntervalSince1970) }

    /// Собеседник в личном чате (первый участник, который не я).
    func peerId(myId: Int) -> Int? {
        guard type != "group" else { return nil }
        return members.first(where: { $0.id != myId })?.id
    }
}

// MARK: - Сообщения

struct Attachment: Identifiable, Equatable, Hashable {
    let id: Int
    let name: String
    let mime: String
    let size: Int
    let url: String

    var isImage: Bool { mime.hasPrefix("image/") }
    var isVideo: Bool { mime.hasPrefix("video/") }
    var isAudio: Bool { mime.hasPrefix("audio/") }
    var isVideoNote: Bool { isVideo && isVideoNoteName(name) }
}

struct Reply: Equatable, Hashable {
    let id: Int
    let author: String
    let text: String
    let hasAttachments: Bool
    let deleted: Bool
}

struct Reaction: Equatable, Hashable {
    let emoji: String
    let count: Int
    let mine: Bool
}

struct PollOption: Equatable, Hashable, Identifiable {
    let id: Int
    let text: String
    let votes: Int
    let mine: Bool
}

struct Poll: Equatable, Hashable, Identifiable {
    let id: Int
    let question: String
    let multiple: Bool
    let anonymous: Bool
    let closed: Bool
    let createdBy: Int
    let options: [PollOption]
    let total: Int
}

struct Message: Identifiable, Equatable {
    let id: Int
    let chatId: Int
    let userId: Int
    let username: String
    let displayName: String
    var text: String
    let createdAt: String
    var editedAt: String
    let mine: Bool
    let attachments: [Attachment]
    let reply: Reply?
    let fwdFrom: String
    let sticker: Bool
    var reactions: [Reaction]
    var poll: Poll?

    /// Стикер-картинка/видео (не текст-эмодзи).
    var isStickerMedia: Bool {
        sticker && attachments.contains { $0.isImage || $0.isVideo }
    }

    /// Кружок-видеосообщение: не стикер, один видеофайл с префиксом `circle-`.
    var isVideoNote: Bool {
        !sticker && attachments.count == 1 && attachments[0].isVideoNote
    }

    var replyPreview: String {
        if let r = reply {
            if r.deleted { return "Сообщение удалено" }
            if !r.text.isEmpty { return r.text }
            return r.hasAttachments ? "Вложение" : ""
        }
        return text.isEmpty ? (attachments.isEmpty ? "" : "Вложение") : text
    }
}

struct PendingOutgoing: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let reply: Reply?
    let files: [PickedFile]
    let createdAt = Date()
}

struct PageInfo: Equatable {
    let title: String
    let type: String
    let channel: Bool
    let members: [Member]
    let myRole: String
    let canManage: Bool
    let muteUntil: Int
    let readUpto: Int
    let typing: [String]
    let pinned: Message?
}

struct MessagesPage: Equatable {
    let messages: [Message]
    let hasMore: Bool
    let info: PageInfo
}

struct UpdatesPage: Equatable {
    let messages: [Message]
    let readUpto: Int
    let typing: [String]
    let deleted: [Int]
    let pinned: Message?
    let delCursor: Int
    let members: [Member]
}

/// Новое сообщение по всем чатам (для уведомлений): /updates/all.
struct AllMessage: Equatable {
    let id: Int
    let chatId: Int
    let chatTitle: String
    let username: String
    let displayName: String
    let text: String
    let createdAt: String
}

struct AllUpdates: Equatable {
    let messages: [AllMessage]
    let cursor: Int
    let deleted: [Int]
    let delCursor: Int
}

struct CursorPair: Equatable {
    let cursor: Int
    let delCursor: Int
}

// MARK: - Авторизация

struct LoginResult: Equatable {
    let ok: Bool
    let need2fa: Bool
    let error: String?
    let attemptsLeft: Int
}

struct RegisterResult: Equatable {
    let ok: Bool
    let pending: Bool
    let message: String?
    let error: String?
}

struct TwoFaSetup: Equatable {
    let secret: String
    let uri: String
}

// MARK: - Поиск

struct SearchHit: Identifiable, Equatable {
    let id: Int
    let chatId: Int
    let chatTitle: String
    let text: String
    let createdAt: String
    let displayName: String
}

// MARK: - Стикеры

struct Sticker: Identifiable, Equatable, Hashable {
    let id: Int
    let url: String
    let mime: String
    let size: Int
    let width: Int
    let height: Int

    var isVideo: Bool { mime.hasPrefix("video/") }
    var isImage: Bool { mime.hasPrefix("image/") }
    var isAnimated: Bool {
        mime == "image/gif" || mime == "image/webp" || mime == "image/apng" || isVideo
    }
}

struct StickerPack: Identifiable, Equatable {
    let id: Int
    let title: String
    let position: Int
    let stickers: [Sticker]
}

struct StickerShareInfo: Equatable {
    let id: Int
    let title: String
    let count: Int
    let stickers: [Sticker]
}

// MARK: - Настройки, сессии, профиль

struct AppSettings: Equatable {
    let notifyMode: String
    let quietStart: String
    let quietEnd: String
    let ntfyTopic: String
    let ntfyEnabled: Bool
    let totpEnabled: Bool
    let ntfyBase: String
}

struct SessionEvent: Identifiable, Equatable {
    let id = UUID()
    let ua: String
    let ip: String
    let createdAt: String
}

struct PushSub: Identifiable, Equatable {
    let id = UUID()
    let ua: String
    let createdAt: String
    let endpoint: String
}

struct SessionsInfo: Equatable {
    let subs: [PushSub]
    let events: [SessionEvent]
    let lastSeen: Int
}

struct BotToken: Identifiable, Equatable {
    let id: Int
    let name: String
    let prefix: String
    let createdAt: String
    let lastUsed: Double
}

struct ProfileInfo: Equatable {
    let id: Int
    let username: String
    let displayName: String
    let bio: String
    let status: String
    let birthday: String
    let lastSeen: Double
    let commonChats: Int
    let isSelf: Bool
    let service: Bool
}

// MARK: - Календарь

struct CalendarItem: Identifiable, Equatable, Hashable {
    let id: String
    let type: String
    let title: String
    let description: String
    let date: String
    let time: String
    let yearly: Bool
    let visibility: String
    let ownerId: Int
    let ownerName: String
    let editable: Bool

    var isBirthday: Bool { type == "birthday" }
    /// Числовой id события (для e-12); nil для дней рождения.
    var eventId: Int? {
        guard type == "event", id.hasPrefix("e-") else { return nil }
        return Int(id.dropFirst(2))
    }
}

struct CalendarData: Equatable {
    let month: String
    let today: String
    let events: [CalendarItem]
    let upcoming: [CalendarItem]
}

// MARK: - Обновление приложения

struct UpdateInfo: Equatable {
    let versionCode: Int
    let versionName: String
    let url: String
    let sha256: String
    let size: Int
    let notes: String
    let publishedAt: String
}

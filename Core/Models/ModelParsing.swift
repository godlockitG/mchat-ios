import Foundation

// MARK: - Низкоуровневые помощники для JSON (сервер отдаёт обычные JSON-объекты)

func jdict(_ o: [String: Any]?, _ key: String) -> [String: Any]? {
    guard let v = o?[key], !(v is NSNull) else { return nil }
    return v as? [String: Any]
}

func jarr(_ o: [String: Any]?, _ key: String) -> [[String: Any]] {
    guard let v = o?[key], !(v is NSNull) else { return [] }
    if let arr = v as? [[String: Any]] { return arr }
    if let arr = v as? [Any] { return arr.compactMap { $0 as? [String: Any] } }
    return []
}

func jstr(_ o: [String: Any]?, _ key: String, _ fallback: String = "") -> String {
    guard let v = o?[key], !(v is NSNull) else { return fallback }
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return fallback
}

func jint(_ o: [String: Any]?, _ key: String, _ fallback: Int = 0) -> Int {
    guard let v = o?[key], !(v is NSNull) else { return fallback }
    if let n = v as? NSNumber { return n.intValue }
    if let s = v as? String, let i = Int(s) { return i }
    return fallback
}

func jdouble(_ o: [String: Any]?, _ key: String, _ fallback: Double = 0) -> Double {
    guard let v = o?[key], !(v is NSNull) else { return fallback }
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String, let d = Double(s) { return d }
    return fallback
}

func jbool(_ o: [String: Any]?, _ key: String, _ fallback: Bool = false) -> Bool {
    guard let v = o?[key], !(v is NSNull) else { return fallback }
    if let n = v as? NSNumber { return n.boolValue }
    if let s = v as? String {
        return ["1", "true", "yes", "on"].contains(s.lowercased())
    }
    if let b = v as? Bool { return b }
    return fallback
}

func jsonDict(from data: Data) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
}

func jlist(_ o: [String: Any]?, _ key: String) -> [String] {
    guard let v = o?[key], !(v is NSNull) else { return [] }
    if let arr = v as? [String] { return arr }
    if let arr = v as? [Any] { return arr.map { String(describing: $0) } }
    return []
}

// MARK: - Парсеры моделей (контракты сверены с /home/now24/portal/messenger_app.py)

func parseUser(_ o: [String: Any]) -> UserLite {
    let username = jstr(o, "username")
    let display = jstr(o, "display_name")
    return UserLite(id: jint(o, "id"), username: username, displayName: display.isEmpty ? username : display)
}

func parseMember(_ o: [String: Any]) -> Member {
    let username = jstr(o, "username")
    let display = jstr(o, "display_name")
    return Member(
        id: jint(o, "id"),
        username: username,
        displayName: display.isEmpty ? username : display,
        role: jstr(o, "role", "member").isEmpty ? "member" : jstr(o, "role", "member")
    )
}

func parseChat(_ o: [String: Any]) -> Chat {
    let title = jstr(o, "title")
    return Chat(
        id: jint(o, "id"),
        type: jstr(o, "type"),
        title: title.isEmpty ? "Чат" : title,
        channel: jbool(o, "channel"),
        ownerId: jint(o, "owner_id"),
        myRole: jstr(o, "my_role", "member").isEmpty ? "member" : jstr(o, "my_role", "member"),
        canManage: jbool(o, "can_manage"),
        pinnedId: jint(o, "pinned_id"),
        inviteToken: jstr(o, "invite_token"),
        bot: jbool(o, "bot"),
        agent: jbool(o, "agent"),
        muteUntil: jint(o, "mute_until"),
        members: jarr(o, "members").map(parseMember),
        lastText: jstr(o, "last_text"),
        lastUser: jstr(o, "last_user"),
        lastAt: jstr(o, "last_at"),
        unread: jint(o, "unread")
    )
}

func parseAttachment(_ o: [String: Any]) -> Attachment {
    let name = jstr(o, "original_name")
    let mime = jstr(o, "mime", "application/octet-stream")
    return Attachment(
        id: jint(o, "id"),
        name: name.isEmpty ? "Файл" : name,
        mime: mime.isEmpty ? "application/octet-stream" : mime,
        size: jint(o, "size"),
        url: jstr(o, "url")
    )
}

func parseReaction(_ o: [String: Any]) -> Reaction {
    Reaction(emoji: jstr(o, "emoji"), count: jint(o, "count"), mine: jbool(o, "mine"))
}

func parseReply(_ o: [String: Any]) -> Reply {
    Reply(
        id: jint(o, "id"),
        author: jstr(o, "author"),
        text: jstr(o, "text"),
        hasAttachments: jbool(o, "attachments"),
        deleted: jbool(o, "deleted")
    )
}

func parsePollOption(_ o: [String: Any]) -> PollOption {
    PollOption(id: jint(o, "id"), text: jstr(o, "text"), votes: jint(o, "votes"), mine: jbool(o, "mine"))
}

func parsePoll(_ o: [String: Any]) -> Poll {
    Poll(
        id: jint(o, "id"),
        question: jstr(o, "question"),
        multiple: jbool(o, "multiple"),
        anonymous: jbool(o, "anonymous"),
        closed: jbool(o, "closed"),
        createdBy: jint(o, "created_by"),
        options: jarr(o, "options").map(parsePollOption),
        total: jint(o, "total")
    )
}

func parseMessage(_ o: [String: Any]) -> Message {
    let rawText = jstr(o, "text")
    let hasEnc = o["enc"] != nil && !(o["enc"] is NSNull)
    let text = rawText.isEmpty && hasEnc ? "Зашифрованное сообщение (не поддерживается)" : rawText
    let username = jstr(o, "username")
    let display = jstr(o, "display_name")
    return Message(
        id: jint(o, "id"),
        chatId: jint(o, "chat_id"),
        userId: jint(o, "user_id"),
        username: username,
        displayName: display.isEmpty ? username : display,
        text: text,
        createdAt: jstr(o, "created_at"),
        editedAt: jstr(o, "edited_at"),
        mine: jbool(o, "mine"),
        attachments: jarr(o, "attachments").map(parseAttachment),
        reply: jdict(o, "reply").map(parseReply),
        fwdFrom: jstr(o, "fwd_from"),
        sticker: jbool(o, "sticker"),
        reactions: jarr(o, "reactions").map(parseReaction),
        poll: jdict(o, "poll").map(parsePoll)
    )
}

func parseMessagesPage(_ obj: [String: Any]) -> MessagesPage {
    let chat = jdict(obj, "chat") ?? [:]
    let info = PageInfo(
        title: jstr(chat, "title"),
        type: jstr(chat, "type"),
        channel: jbool(chat, "channel"),
        members: jarr(chat, "members").map(parseMember),
        myRole: jstr(chat, "my_role", "member").isEmpty ? "member" : jstr(chat, "my_role", "member"),
        canManage: jbool(chat, "can_manage"),
        muteUntil: jint(obj, "mute_until"),
        readUpto: jint(obj, "read_upto"),
        typing: jlist(obj, "typing"),
        pinned: jdict(obj, "pinned").map(parseMessage)
    )
    return MessagesPage(
        messages: jarr(obj, "messages").map(parseMessage),
        hasMore: jbool(obj, "has_more"),
        info: info
    )
}

func parseUpdatesPage(_ obj: [String: Any]) -> UpdatesPage {
    UpdatesPage(
        messages: jarr(obj, "messages").map(parseMessage),
        readUpto: jint(obj, "read_upto"),
        typing: jlist(obj, "typing"),
        deleted: jarr(obj, "deleted").map { jint($0, "message_id") }.filter { $0 > 0 },
        pinned: jdict(obj, "pinned").map(parseMessage),
        delCursor: jint(obj, "del_cursor"),
        members: jarr(obj, "members").map(parseMember)
    )
}

func parseAllUpdates(_ obj: [String: Any]) -> AllUpdates {
    let messages: [AllMessage] = jarr(obj, "messages").map { o in
        AllMessage(
            id: jint(o, "id"),
            chatId: jint(o, "chat_id"),
            chatTitle: jstr(o, "chat_title"),
            username: jstr(o, "username"),
            displayName: jstr(o, "display_name"),
            text: jstr(o, "text"),
            createdAt: jstr(o, "created_at")
        )
    }
    let deleted: [Int] = jarr(obj, "deleted").compactMap { o in
        let chatId = jint(o, "chat_id")
        let mid = jint(o, "message_id")
        return (chatId > 0 && mid > 0) ? mid : nil
    }
    return AllUpdates(
        messages: messages,
        cursor: jint(obj, "cursor"),
        deleted: deleted,
        delCursor: jint(obj, "del_cursor")
    )
}

func parseSettings(_ obj: [String: Any]) -> AppSettings {
    let s = jdict(obj, "settings") ?? [:]
    let base = jstr(obj, "ntfy_base", "https://ntfy.sh")
    let ntfyEnabled = jint(s, "ntfy_enabled") == 1 || jbool(s, "ntfy_enabled")
    return AppSettings(
        notifyMode: jstr(s, "notify_mode", "all").isEmpty ? "all" : jstr(s, "notify_mode", "all"),
        quietStart: jstr(s, "quiet_start"),
        quietEnd: jstr(s, "quiet_end"),
        ntfyTopic: jstr(s, "ntfy_topic"),
        ntfyEnabled: ntfyEnabled,
        totpEnabled: jbool(obj, "totp_enabled") || jbool(s, "totp_enabled"),
        ntfyBase: base.isEmpty ? "https://ntfy.sh" : base
    )
}

func parseSessions(_ obj: [String: Any]) -> SessionsInfo {
    let subs: [PushSub] = jarr(obj, "subs").map {
        PushSub(ua: jstr($0, "ua"), createdAt: jstr($0, "created_at"), endpoint: jstr($0, "endpoint"))
    }
    let events: [SessionEvent] = jarr(obj, "events").map {
        SessionEvent(ua: jstr($0, "ua"), ip: jstr($0, "ip"), createdAt: jstr($0, "created_at"))
    }
    return SessionsInfo(subs: subs, events: events, lastSeen: jint(obj, "last_seen"))
}

func parseBotToken(_ t: [String: Any]) -> BotToken {
    BotToken(
        id: jint(t, "id"),
        name: jstr(t, "name"),
        prefix: jstr(t, "prefix"),
        createdAt: jstr(t, "created_at"),
        lastUsed: jdouble(t, "last_used")
    )
}

func parseProfile(_ p: [String: Any]) -> ProfileInfo {
    ProfileInfo(
        id: jint(p, "id"),
        username: jstr(p, "username"),
        displayName: jstr(p, "display_name"),
        bio: jstr(p, "bio"),
        status: jstr(p, "status"),
        birthday: jstr(p, "birthday"),
        lastSeen: jdouble(p, "last_seen"),
        commonChats: jint(p, "common_chats"),
        isSelf: jbool(p, "is_self"),
        service: jbool(p, "service")
    )
}

func parseSticker(_ o: [String: Any]) -> Sticker {
    Sticker(
        id: jint(o, "id"),
        url: jstr(o, "url"),
        mime: jstr(o, "mime"),
        size: jint(o, "size"),
        width: jint(o, "width"),
        height: jint(o, "height")
    )
}

func parseStickerPack(_ o: [String: Any]) -> StickerPack {
    StickerPack(
        id: jint(o, "id"),
        title: jstr(o, "title"),
        position: jint(o, "position"),
        stickers: jarr(o, "stickers").map(parseSticker)
    )
}

func parseStickerShareInfo(_ pk: [String: Any]) -> StickerShareInfo {
    StickerShareInfo(
        id: jint(pk, "id"),
        title: jstr(pk, "title"),
        count: jint(pk, "count"),
        stickers: jarr(pk, "stickers").map(parseSticker)
    )
}

func parseCalendarItem(_ o: [String: Any]) -> CalendarItem {
    CalendarItem(
        id: jstr(o, "id"),
        type: jstr(o, "type"),
        title: jstr(o, "title"),
        description: jstr(o, "description"),
        date: jstr(o, "date"),
        time: jstr(o, "time"),
        yearly: jbool(o, "yearly"),
        visibility: jstr(o, "visibility"),
        ownerId: jint(o, "owner_id"),
        ownerName: jstr(o, "owner_name"),
        editable: jbool(o, "editable")
    )
}

func parseCalendarData(_ o: [String: Any]) -> CalendarData {
    CalendarData(
        month: jstr(o, "month"),
        today: jstr(o, "today"),
        events: jarr(o, "events").map(parseCalendarItem),
        upcoming: jarr(o, "upcoming").map(parseCalendarItem)
    )
}

func parseAvatarVersions(_ obj: [String: Any]) -> [Int: Int] {
    guard let av = jdict(obj, "avatars") else { return [:] }
    var out: [Int: Int] = [:]
    for (k, v) in av {
        if let uid = Int(k), let n = v as? NSNumber {
            out[uid] = n.intValue
        }
    }
    return out
}

func parseSearchHit(_ o: [String: Any]) -> SearchHit {
    SearchHit(
        id: jint(o, "id"),
        chatId: jint(o, "chat_id"),
        chatTitle: jstr(o, "chat_title"),
        text: jstr(o, "text"),
        createdAt: jstr(o, "created_at"),
        displayName: jstr(o, "display_name")
    )
}

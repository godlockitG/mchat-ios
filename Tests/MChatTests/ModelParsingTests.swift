import XCTest
@testable import MChat

final class ModelParsingTests: XCTestCase {
    func testParseUserFallbackToUsername() {
        let u = parseUser(["id": 7, "username": "ivan", "display_name": ""])
        XCTAssertEqual(u.id, 7)
        XCTAssertEqual(u.username, "ivan")
        XCTAssertEqual(u.displayName, "ivan")
    }

    func testParseChatWithMembersAndFlags() {
        let o: [String: Any] = [
            "id": 3, "type": "group", "title": "", "channel": 1,
            "my_role": "owner", "can_manage": true, "pinned_id": 9,
            "mute_until": 123, "unread": 4, "last_text": "Привет",
            "last_user": "Анна", "last_at": "2026-12-21 10:00:00",
            "members": [
                ["id": 1, "username": "me", "display_name": "Я", "role": "owner"],
                ["id": 2, "username": "anna", "display_name": "", "role": "member"]
            ]
        ]
        let c = parseChat(o)
        XCTAssertEqual(c.id, 3)
        XCTAssertEqual(c.title, "Чат")
        XCTAssertTrue(c.channel)
        XCTAssertTrue(c.canManage)
        XCTAssertEqual(c.myRole, "owner")
        XCTAssertEqual(c.members.count, 2)
        XCTAssertEqual(c.members[1].displayName, "anna")
        XCTAssertEqual(c.members[1].role, "member")
        XCTAssertEqual(c.unread, 4)
    }

    func testParseMessageFull() {
        let o: [String: Any] = [
            "id": 15, "chat_id": 3, "user_id": 2, "username": "anna",
            "display_name": "Анна", "text": "Привет", "created_at": "2026-12-21 10:00:00",
            "mine": false, "sticker": false, "fwd_from": "Петя",
            "attachments": [
                ["id": 5, "original_name": "voice-1.m4a", "mime": "audio/mp4", "size": 1000, "url": "/api/messenger/file/5"]
            ],
            "reply": ["id": 12, "author": "Я", "text": "Цитата", "attachments": false, "deleted": false],
            "reactions": [["emoji": "👍", "count": 2, "mine": true]],
            "poll": [
                "id": 4, "question": "Куда?", "multiple": true, "anonymous": false,
                "closed": false, "created_by": 2, "total": 3,
                "options": [["id": 10, "text": "В лес", "votes": 2, "mine": true]]
            ]
        ]
        let m = parseMessage(o)
        XCTAssertEqual(m.id, 15)
        XCTAssertEqual(m.displayName, "Анна")
        XCTAssertEqual(m.reply?.text, "Цитата")
        XCTAssertEqual(m.reactions.first?.emoji, "👍")
        XCTAssertEqual(m.reactions.first?.count, 2)
        XCTAssertEqual(m.poll?.question, "Куда?")
        XCTAssertEqual(m.poll?.options.first?.votes, 2)
        XCTAssertEqual(m.attachments.first?.id, 5)
        XCTAssertFalse(m.isVideoNote)
        XCTAssertFalse(m.isStickerMedia)
    }

    func testParseEncryptedMessageFallback() {
        let m = parseMessage(["id": 1, "text": "", "enc": ["v": 1]])
        XCTAssertEqual(m.text, "Зашифрованное сообщение (не поддерживается)")
    }

    func testParseMessagesPage() {
        let obj: [String: Any] = [
            "messages": [["id": 1, "text": "a"], ["id": 2, "text": "b"]],
            "has_more": true, "read_upto": 2, "typing": ["Анна"], "mute_until": 0,
            "chat": [
                "title": "Группа", "type": "group", "my_role": "admin", "can_manage": true,
                "members": [["id": 1, "username": "me", "display_name": "Я", "role": "admin"]]
            ]
        ]
        let page = parseMessagesPage(obj)
        XCTAssertEqual(page.messages.count, 2)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.info.title, "Группа")
        XCTAssertEqual(page.info.myRole, "admin")
        XCTAssertTrue(page.info.canManage)
        XCTAssertEqual(page.info.typing, ["Анна"])
        XCTAssertEqual(page.info.readUpto, 2)
    }

    func testParseUpdatesPageDeletedAndDelCursor() {
        let obj: [String: Any] = [
            "messages": [["id": 20, "text": "new"]],
            "read_upto": 20, "typing": [], "del_cursor": 77,
            "deleted": [["seq": 77, "message_id": 18], ["seq": 76, "message_id": 17]]
        ]
        let upd = parseUpdatesPage(obj)
        XCTAssertEqual(upd.messages.first?.id, 20)
        XCTAssertEqual(upd.deleted, [18, 17])
        XCTAssertEqual(upd.delCursor, 77)
        XCTAssertEqual(upd.readUpto, 20)
    }

    func testParseAllUpdates() {
        let obj: [String: Any] = [
            "cursor": 55, "del_cursor": 8,
            "messages": [[
                "id": 54, "chat_id": 3, "chat_title": "Анна", "username": "anna",
                "display_name": "Анна", "text": "Привет", "created_at": "2026-12-21 10:00:00"
            ]],
            "deleted": [["seq": 8, "chat_id": 3, "message_id": 40]]
        ]
        let all = parseAllUpdates(obj)
        XCTAssertEqual(all.cursor, 55)
        XCTAssertEqual(all.delCursor, 8)
        XCTAssertEqual(all.messages.first?.chatTitle, "Анна")
        XCTAssertEqual(all.deleted, [40])
    }

    func testParseSettings() {
        let s = parseSettings([
            "settings": ["notify_mode": "mentions", "quiet_start": "23:00", "quiet_end": "08:00",
                         "ntfy_topic": "mchat-abc", "ntfy_enabled": 1],
            "ntfy_base": "https://ntfy.sh", "totp_enabled": true
        ])
        XCTAssertEqual(s.notifyMode, "mentions")
        XCTAssertEqual(s.quietStart, "23:00")
        XCTAssertTrue(s.ntfyEnabled)
        XCTAssertTrue(s.totpEnabled)
        XCTAssertEqual(s.ntfyTopic, "mchat-abc")
        let defaults = parseSettings([:])
        XCTAssertEqual(defaults.notifyMode, "all")
        XCTAssertEqual(defaults.ntfyBase, "https://ntfy.sh")
    }

    func testParseStickerPackAndShare() {
        let pack = parseStickerPack([
            "id": 9, "title": "Коты", "position": 2,
            "stickers": [["id": 1, "url": "/api/messenger/sticker/1", "mime": "image/webp", "size": 10, "width": 64, "height": 64]]
        ])
        XCTAssertEqual(pack.stickers.count, 1)
        XCTAssertTrue(pack.stickers[0].isAnimated)
        let share = parseStickerShareInfo(["id": 9, "title": "Коты", "count": 1, "stickers": []])
        XCTAssertEqual(share.count, 1)
    }

    func testParseCalendarData() {
        let cal = parseCalendarData([
            "month": "2026-12", "today": "2026-12-21",
            "events": [["id": "e-4", "type": "event", "title": "Встреча", "date": "2026-12-25",
                        "time": "18:00", "editable": true, "visibility": "private"]],
            "upcoming": [["id": "b-2", "type": "birthday", "title": "День рождения: Анна",
                          "date": "2026-12-30", "owner_id": 2, "owner_name": "Анна", "yearly": true]]
        ])
        XCTAssertEqual(cal.month, "2026-12")
        XCTAssertEqual(cal.events.first?.eventId, 4)
        XCTAssertEqual(cal.upcoming.first?.isBirthday, true)
        XCTAssertNil(cal.upcoming.first?.eventId)
    }

    func testParseAvatarVersionsAndProfile() {
        let versions = parseAvatarVersions(["avatars": ["5": 1700000000, "12": 42], "animated": [5]])
        XCTAssertEqual(versions[5], 1700000000)
        XCTAssertEqual(versions[12], 42)
        let pr = parseProfile(["id": 1, "username": "me", "display_name": "Я", "bio": "hi",
                               "status": "ok", "birthday": "12-31", "last_seen": 100.5,
                               "common_chats": 3, "is_self": true])
        XCTAssertEqual(pr.lastSeen, 100.5)
        XCTAssertEqual(pr.commonChats, 3)
        XCTAssertTrue(pr.isSelf)
    }

    func testParseSessionsAndBotToken() {
        let s = parseSessions(["subs": [["ua": "Safari", "created_at": "2026-12-20", "endpoint": "https://x"]],
                               "events": [["ua": "Android", "ip": "1.2.3.4", "created_at": "2026-12-21"]],
                               "last_seen": 999])
        XCTAssertEqual(s.subs.first?.ua, "Safari")
        XCTAssertEqual(s.events.first?.ip, "1.2.3.4")
        XCTAssertEqual(s.lastSeen, 999)
        let t = parseBotToken(["id": 3, "name": "Бот", "prefix": "mchat_abc", "created_at": "2026-12-21", "last_used": 5.5])
        XCTAssertEqual(t.prefix, "mchat_abc")
        XCTAssertEqual(t.lastUsed, 5.5)
    }

    func testJsonHelpersTolerateTypes() {
        let o: [String: Any] = ["a": "5", "b": NSNumber(value: true), "c": NSNull(), "d": 2.5]
        XCTAssertEqual(jint(o, "a"), 5)
        XCTAssertTrue(jbool(o, "b"))
        XCTAssertEqual(jstr(o, "c", "fallback"), "fallback")
        XCTAssertEqual(jdouble(o, "d"), 2.5)
        XCTAssertEqual(jarr(o, "missing").count, 0)
    }
}

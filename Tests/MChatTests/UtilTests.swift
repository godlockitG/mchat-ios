import XCTest
@testable import MChat

final class UtilTests: XCTestCase {
    func testCapitalizeMessageStart() {
        XCTAssertEqual(capitalizeMessageStart("привет мир"), "Привет мир")
        XCTAssertEqual(capitalizeMessageStart("  привет"), "  Привет")
        XCTAssertEqual(capitalizeMessageStart("Привет"), "Привет")
        XCTAssertEqual(capitalizeMessageStart("123 abc"), "123 abc")
        XCTAssertEqual(capitalizeMessageStart(""), "")
        XCTAssertEqual(capitalizeMessageStart("   "), "   ")
        XCTAssertEqual(capitalizeMessageStart("hello WORLD"), "Hello WORLD")
    }

    func testFileNames() {
        XCTAssertEqual(videoNoteFileName(ts: 1700000000000), "circle-1700000000000.mp4")
        XCTAssertTrue(isVideoNoteName("circle-123.mp4"))
        XCTAssertFalse(isVideoNoteName("video.mp4"))
        XCTAssertEqual(voiceFileName(ts: 42), "voice-42.m4a")
        XCTAssertTrue(isVoiceName("voice-42.m4a"))
    }

    func testMessagePreviewAndNotificationLine() {
        XCTAssertEqual(messagePreview(text: " Привет ", hasAttachments: false, sticker: false), "Привет")
        XCTAssertEqual(messagePreview(text: "", hasAttachments: true, sticker: false), "Вложение")
        XCTAssertEqual(messagePreview(text: "", hasAttachments: false, sticker: true), "Стикер")
        XCTAssertEqual(messagePreview(text: "", hasAttachments: false, sticker: false), "Сообщение")
        XCTAssertEqual(notificationLine(displayName: "Анна", preview: "Привет", isGroup: true), "Анна: Привет")
        XCTAssertEqual(notificationLine(displayName: "Анна", preview: "Привет", isGroup: false), "Привет")
        XCTAssertEqual(notificationLine(displayName: " ", preview: "Привет", isGroup: true), "Привет")
    }

    func testQuietHours() {
        XCTAssertEqual(parseHm("23:00"), 1380)
        XCTAssertEqual(parseHm("8:05"), 485)
        XCTAssertNil(parseHm("24:00"))
        XCTAssertNil(parseHm("12:60"))
        XCTAssertNil(parseHm("abc"))
        // 23:00–08:00 переходит через полночь
        XCTAssertTrue(inQuietHours(minuteOfDay: 23 * 60 + 30, start: "23:00", end: "08:00"))
        XCTAssertTrue(inQuietHours(minuteOfDay: 7 * 60 + 59, start: "23:00", end: "08:00"))
        XCTAssertFalse(inQuietHours(minuteOfDay: 8 * 60, start: "23:00", end: "08:00"))
        XCTAssertFalse(inQuietHours(minuteOfDay: 12 * 60, start: "23:00", end: "08:00"))
        // дневной интервал
        XCTAssertTrue(inQuietHours(minuteOfDay: 13 * 60, start: "13:00", end: "14:00"))
        XCTAssertFalse(inQuietHours(minuteOfDay: 14 * 60, start: "13:00", end: "14:00"))
        // пустые/равные — не тихие часы
        XCTAssertFalse(inQuietHours(minuteOfDay: 600, start: "", end: ""))
        XCTAssertFalse(inQuietHours(minuteOfDay: 600, start: "10:00", end: "10:00"))
    }

    func testShouldNotifyMessage() {
        XCTAssertTrue(shouldNotifyMessage(mode: "all", quietStart: "", quietEnd: "", nowMinuteOfDay: 600, text: "Привет", username: "me"))
        XCTAssertFalse(shouldNotifyMessage(mode: "mute", quietStart: "", quietEnd: "", nowMinuteOfDay: 600, text: "Привет", username: "me"))
        XCTAssertFalse(shouldNotifyMessage(mode: "all", quietStart: "09:00", quietEnd: "11:00", nowMinuteOfDay: 600, text: "x", username: "me"))
        XCTAssertTrue(shouldNotifyMessage(mode: "mentions", quietStart: "", quietEnd: "", nowMinuteOfDay: 600, text: "Эй @ME!", username: "me"))
        XCTAssertFalse(shouldNotifyMessage(mode: "mentions", quietStart: "", quietEnd: "", nowMinuteOfDay: 600, text: "Просто текст", username: "me"))
        XCTAssertFalse(shouldNotifyMessage(mode: "mentions", quietStart: "", quietEnd: "", nowMinuteOfDay: 600, text: "@me", username: ""))
    }

    func testSizeFormatting() {
        XCTAssertEqual(fmtSize(0), "0 Б")
        XCTAssertEqual(fmtSize(1023), "1023 Б")
        XCTAssertEqual(fmtSize(1024), "1,0 КБ")
        XCTAssertEqual(fmtSize(1536), "1,5 КБ")
        XCTAssertEqual(fmtSize(1024 * 1024), "1,0 МБ")
        XCTAssertEqual(fmtSize(3 * 1024 * 1024 / 2), "1,5 МБ")
        XCTAssertEqual(fmtSize(1024 * 1024 * 1024), "1,0 ГБ")
    }

    func testTimeFormatting() {
        XCTAssertEqual(fmtMessageTime("2026-12-21 09:05:33"), "09:05")
        XCTAssertEqual(fmtMessageTime("short"), "short")
        XCTAssertEqual(formatMediaTime(0), "0:00")
        XCTAssertEqual(formatMediaTime(65.4), "1:05")
        XCTAssertEqual(formatMediaTime(3725), "1:02:05")
        XCTAssertEqual(formatMediaTime(-5), "0:00")
    }

    func testFmtTimeTodayAndOtherDay() {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let now = Date()
        let todayStr = f.string(from: now)
        XCTAssertEqual(fmtTime(todayStr), fmtMessageTime(todayStr))
        XCTAssertEqual(fmtTime("2020-01-02 03:04:05"), "02.01.20")
        XCTAssertEqual(fmtTime("мусор"), "мусор")
    }

    func testBirthdayAndAgo() {
        XCTAssertEqual(fmtBirthday("12-31"), "31.12")
        XCTAssertEqual(fmtBirthday("1999-05-09"), "09.05.1999")
        XCTAssertEqual(fmtBirthday(""), "")
        XCTAssertEqual(normalizeBirthdayInput("12-31"), "12-31")
        XCTAssertEqual(normalizeBirthdayInput("2001-02-28"), "02-28")
        XCTAssertEqual(normalizeBirthdayInput(""), "")
        XCTAssertNil(normalizeBirthdayInput("02-30"))
        XCTAssertNil(normalizeBirthdayInput("13-01"))
        XCTAssertNil(normalizeBirthdayInput("1231"))
        XCTAssertEqual(agoText(10), "только что")
        XCTAssertEqual(agoText(120), "2 мин назад")
        XCTAssertEqual(agoText(7200), "2 ч назад")
        XCTAssertEqual(agoText(172800), "2 дн назад")
    }

    func testCalendarMath() {
        XCTAssertEqual(monthTitle("2026-12"), "Декабрь 2026")
        XCTAssertEqual(monthTitle("2026-01"), "Январь 2026")
        XCTAssertEqual(shiftMonth("2026-12", by: 1), "2027-01")
        XCTAssertEqual(shiftMonth("2026-01", by: -1), "2025-12")
        XCTAssertEqual(shiftMonth("2026-06", by: -6), "2025-12")
        XCTAssertEqual(fmtDateRu("2026-12-21"), "21.12.2026")
        XCTAssertEqual(fmtDateRu("bad"), "bad")
        // декабрь 2026: 1 декабря — вторник → 1 пустая клетка (пн)
        let cells = calendarGridCells(month: "2026-12")
        XCTAssertNil(cells[0])
        XCTAssertEqual(cells[1], "2026-12-01")
        XCTAssertEqual(cells.count % 7, 0)
        XCTAssertEqual(cells.compactMap { $0 }.count, 31)
        // февраль 2027: 28 дней, 1 февраля — понедельник
        let feb = calendarGridCells(month: "2027-02")
        XCTAssertEqual(feb.first, "2027-02-01")
        XCTAssertEqual(feb.compactMap { $0 }.count, 28)
        XCTAssertEqual(feb.count % 7, 0)
        XCTAssertTrue(calendarGridCells(month: "nope").isEmpty)
    }

    func testSafeFileNameAndMimeDetection() {
        XCTAssertEqual(safeFileName("a/b\\c:d*.png"), "a_b_c_d_.png")
        XCTAssertEqual(safeFileName("   "), "file")
        XCTAssertEqual(detectImageMime(Data([0xFF, 0xD8, 0xFF, 0xE0])), "image/jpeg")
        XCTAssertEqual(detectImageMime(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])), "image/png")
        XCTAssertEqual(detectImageMime(Data("GIF89a".utf8)), "image/gif")
        XCTAssertEqual(detectImageMime(Data("RIFF1234WEBP".utf8)), "image/webp")
        XCTAssertNil(detectImageMime(Data("hello".utf8)))
        XCTAssertEqual(fileExtension(forMime: "image/webp"), "webp")
        XCTAssertEqual(fileExtension(forMime: "video/mp4"), "mp4")
    }

    func testSSEParser() {
        var p = SSEParser()
        XCTAssertNil(p.feed(line: ": ping"))
        XCTAssertNil(p.feed(line: "retry: 3000"))
        XCTAssertNil(p.feed(line: "data: {\"a\":1}"))
        XCTAssertEqual(p.feed(line: ""), "{\"a\":1}")
        XCTAssertNil(p.feed(line: ""))
        XCTAssertNil(p.feed(line: "data: line1"))
        XCTAssertNil(p.feed(line: "data:  line2"))
        XCTAssertEqual(p.feed(line: ""), "line1\nline2")
    }
}

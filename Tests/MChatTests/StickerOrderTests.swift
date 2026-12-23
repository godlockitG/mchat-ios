import XCTest
@testable import MChat

final class StickerOrderTests: XCTestCase {
    private func pack(_ id: Int, _ title: String, position: Int = 1) -> StickerPack {
        StickerPack(id: id, title: title, position: position, stickers: [])
    }

    func testBuiltinCategoriesAreSixAndInSyncWithAndroid() {
        XCTAssertEqual(STICKER_CATS.count, 6)
        XCTAssertEqual(STICKER_CATS.map { $0.key }, ["smile", "gesture", "love", "animals", "food", "party"])
        XCTAssertEqual(STICKER_CATS.map { $0.emoji }, ["😀", "👍", "❤️", "🐶", "🍔", "🎉"])
        XCTAssertEqual(builtinStickerGroupKeys(), ["cat:smile", "cat:gesture", "cat:love", "cat:animals", "cat:food", "cat:party"])
        XCTAssertTrue(STICKER_CATS.allSatisfy { !$0.emojis.isEmpty })
        XCTAssertEqual(STICKER_CATS[0].emojis.first, "😀")
        XCTAssertTrue(STICKER_CATS[0].emojis.contains("🤕"))
    }

    func testNormalizeStartsWithBuiltinsWhenNothingSaved() {
        let order = normalizeStickerOrder(current: [], packs: [])
        XCTAssertEqual(order, builtinStickerGroupKeys())
    }

    func testNewPacksGoToFrontNewestFirst() {
        let packs = [pack(1, "Старый", position: 1), pack(2, "Новый", position: 3), pack(3, "Средний", position: 2)]
        let order = normalizeStickerOrder(current: builtinStickerGroupKeys(), packs: packs)
        XCTAssertEqual(Array(order.prefix(3)), ["pack:2", "pack:3", "pack:1"])
        XCTAssertEqual(Array(order.dropFirst(3)), builtinStickerGroupKeys())
    }

    func testSavedOrderPreservedAndInvalidDropped() {
        let saved = ["pack:9", "cat:party", "cat:smile", "cat:party", "bogus", "pack:5", "cat:smile"]
        let packs = [pack(5, "Мой", position: 1), pack(7, "Новый", position: 2)]
        let order = normalizeStickerOrder(current: saved, packs: packs)
        // pack:9 и bogus выброшены, дубли убраны; новый pack:7 — в начало; недостающие категории — в конец
        XCTAssertEqual(Array(order.prefix(3)), ["pack:7", "pack:5", "cat:party"])
        XCTAssertTrue(order.contains("cat:smile"))
        XCTAssertFalse(order.contains("pack:9"))
        XCTAssertFalse(order.contains("bogus"))
        XCTAssertEqual(order.count, Set(order).count)
        XCTAssertEqual(Set(order), Set(builtinStickerGroupKeys() + ["pack:5", "pack:7"]))
    }

    func testMoveGroupBothDirectionsAndBuiltins() {
        let start = builtinStickerGroupKeys()
        let moved = moveStickerGroup(order: start, key: "cat:smile", delta: 1)
        XCTAssertEqual(moved, ["cat:gesture", "cat:smile", "cat:love", "cat:animals", "cat:food", "cat:party"])
        XCTAssertEqual(moveStickerGroup(order: start, key: "cat:smile", delta: -1), start)
        XCTAssertEqual(moveStickerGroup(order: start, key: "cat:party", delta: 1), start)
        let left = moveStickerGroup(order: start, key: "cat:party", delta: -1)
        XCTAssertEqual(left, ["cat:smile", "cat:gesture", "cat:love", "cat:animals", "cat:party", "cat:food"])
        XCTAssertEqual(moveStickerGroup(order: start, key: "cat:unknown", delta: 1), start)
    }

    func testPrependPack() {
        let start = ["cat:smile", "pack:1", "cat:gesture"]
        XCTAssertEqual(prependStickerPack(order: start, packId: 2), ["pack:2", "cat:smile", "pack:1", "cat:gesture"])
        XCTAssertEqual(prependStickerPack(order: start, packId: 1), ["pack:1", "cat:smile", "cat:gesture"])
    }

    func testGroupTitlesAndEmoji() {
        let packs = [pack(4, ""), pack(5, "Коты")]
        XCTAssertEqual(stickerGroupTitle("cat:smile", packs: packs), "Смайлы")
        XCTAssertEqual(stickerGroupTitle("cat:party", packs: packs), "Праздник")
        XCTAssertEqual(stickerGroupTitle("pack:4", packs: packs), "Мои стикеры")
        XCTAssertEqual(stickerGroupTitle("pack:5", packs: packs), "Коты")
        XCTAssertEqual(stickerGroupTitle("pack:99", packs: packs), "Стикеры и смайлики")
        XCTAssertEqual(stickerGroupEmoji("cat:food"), "🍔")
    }

    func testShareTokenExtractionAndLink() {
        XCTAssertEqual(stickerShareToken(from: "https://godlockitserv.duckdns.org/messenger/?stickers=abc12345"), "abc12345")
        XCTAssertEqual(stickerShareToken(from: "Смотри /messenger/?stickers=deadbeef"), "deadbeef")
        XCTAssertNil(stickerShareToken(from: "просто текст"))
        XCTAssertNil(stickerShareToken(from: "/messenger/?stickers=short"))
        XCTAssertEqual(fullStickerShareLink("/messenger/?stickers=abc"), BASE_URL + "/messenger/?stickers=abc")
        XCTAssertEqual(fullStickerShareLink("https://example.com/x"), "https://example.com/x")
    }
}

final class UpdateTests: XCTestCase {
    private let valid = """
    {"versionCode": 15, "versionName": "3.2",
     "url": "https://godlockitserv.duckdns.org/static/messenger/updates/mchat-3.2.apk",
     "sha256": "007ce62d93eaf5ff3631fdf85fac6eaa3b0caf6a63cb53518ff9b6da0343509a",
     "size": 12548649, "notes": "Исправления", "publishedAt": "2026-12-17T17:14:33+03:00"}
    """

    func testValidManifestParsed() throws {
        let info = try parseUpdateInfo(json: valid)
        XCTAssertEqual(info.versionCode, 15)
        XCTAssertEqual(info.versionName, "3.2")
        XCTAssertEqual(info.size, 12548649)
        XCTAssertEqual(info.sha256, "007ce62d93eaf5ff3631fdf85fac6eaa3b0caf6a63cb53518ff9b6da0343509a")
        XCTAssertEqual(info.notes, "Исправления")
        XCTAssertFalse(Updater.isNewer(info, currentCode: 15))
        XCTAssertTrue(Updater.isNewer(info, currentCode: 14))
    }

    func testHttpsTestFlightOrAppStoreLinkAccepted() throws {
        let json = valid.replacingOccurrences(of: "https://godlockitserv.duckdns.org/static/messenger/updates/mchat-3.2.apk",
                                              with: "https://testflight.apple.com/join/abcdEFGH")
        XCTAssertEqual(try parseUpdateInfo(json: json).url, "https://testflight.apple.com/join/abcdEFGH")
    }

    func testRejectsInvalidManifest() {
        XCTAssertThrowsError(try parseUpdateInfo(json: "not json"))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "\"versionCode\": 15", with: "\"versionCode\": 0")))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "\"3.2\"", with: "\"\"")))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "https://godlockitserv", with: "http://godlockitserv")))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "mchat-3.2.apk", with: "../mchat.apk")))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "007ce62d", with: "zzz")))
        XCTAssertThrowsError(try parseUpdateInfo(json: valid.replacingOccurrences(of: "\"size\": 12548649", with: "\"size\": 0")))
    }

    func testCurrentVersionFromBundle() {
        let v = Updater.currentVersion()
        XCTAssertGreaterThan(v.code, 0)
        XCTAssertFalse(v.name.isEmpty)
    }
}

final class MultipartTests: XCTestCase {
    func testMultipartBodyFormat() {
        var form = MultipartForm(boundary: "BOUND")
        form.addField(name: "chat_id", value: "5")
        form.addField(name: "text", value: "Привет")
        form.addFile(name: "files", filename: "a\"b.txt", mime: "text/plain", data: Data("hello".utf8))
        let body = String(data: form.finalized(), encoding: .utf8) ?? ""
        XCTAssertEqual(form.contentType, "multipart/form-data; boundary=BOUND")
        XCTAssertTrue(body.contains("--BOUND\r\nContent-Disposition: form-data; name=\"chat_id\"\r\n\r\n5\r\n"))
        XCTAssertTrue(body.contains("Content-Disposition: form-data; name=\"text\"\r\n\r\nПривет\r\n"))
        XCTAssertTrue(body.contains("Content-Disposition: form-data; name=\"files\"; filename=\"a_b.txt\"\r\nContent-Type: text/plain\r\n\r\nhello\r\n"))
        XCTAssertTrue(body.hasSuffix("--BOUND--\r\n"))
    }

    func testMultipartSanitizeHeaderInjection() {
        var form = MultipartForm(boundary: "B")
        form.addFile(name: "files", filename: "evil\r\nX: y.txt", mime: "text/plain", data: Data())
        let body = String(data: form.finalized(), encoding: .utf8) ?? ""
        let disposition = body.components(separatedBy: "\r\n").filter { $0.hasPrefix("Content-Disposition") }.first ?? ""
        XCTAssertEqual(disposition, "Content-Disposition: form-data; name=\"files\"; filename=\"evil__X: y.txt\"")
    }
}

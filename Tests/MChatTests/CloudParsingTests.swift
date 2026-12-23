import XCTest
@testable import MChat

final class CloudParsingTests: XCTestCase {
    func testParseListingEntriesFromDir() {
        let obj: [String: Any] = [
            "entries": [
                ["name": "Docs", "type": "dir"],
                ["name": "photo.jpg", "type": "file", "kind": "image", "size": 2048, "size_text": "2 КБ", "mtime": 1766000000, "thumb": "/api/cloud/file?path=photo.jpg"],
                ["name": "odd.bin", "type": "file", "size": 10]
            ],
            "shared": [
                ["name": "Общая", "owner": "anna", "access": "write", "path": "@42"]
            ],
            "access": "owner",
            "used": 4096,
            "quota": 21474836480,
            "crumbs": [
                ["name": "Облако", "path": ""],
                ["name": "Docs", "path": "Docs"]
            ]
        ]
        let l = parseCloudListing(obj, dir: "Docs")
        XCTAssertEqual(l.entries.count, 3)
        XCTAssertEqual(l.entries[0].path, "Docs/Docs")
        XCTAssertTrue(l.entries[0].isDir)
        XCTAssertEqual(l.entries[0].icon, "folder.fill")
        XCTAssertEqual(l.entries[1].path, "Docs/photo.jpg")
        XCTAssertEqual(l.entries[1].kind, "image")
        XCTAssertEqual(l.entries[1].icon, "photo.fill")
        XCTAssertEqual(l.entries[2].icon, "doc.fill")
        XCTAssertEqual(l.shared.first?.path, "@42")
        XCTAssertEqual(l.shared.first?.access, "write")
        XCTAssertEqual(l.access, "owner")
        XCTAssertEqual(l.used, 4096)
        XCTAssertEqual(l.quota, 21474836480)
        XCTAssertEqual(l.crumbs.last?.path, "Docs")
    }

    func testParseListingUsesServerPathAndRootDefaults() {
        let l = parseCloudListing(["entries": [["name": "a.txt", "type": "file", "path": "@7/a.txt"]]], dir: "")
        XCTAssertEqual(l.entries.first?.path, "@7/a.txt")
        XCTAssertEqual(l.access, "owner")
        XCTAssertEqual(l.entries.first?.path, "@7/a.txt")

        let root = parseCloudListing(["entries": [["name": "b.txt", "type": "file"]]], dir: "")
        XCTAssertEqual(root.entries.first?.path, "b.txt")
        XCTAssertTrue(root.shared.isEmpty)
        XCTAssertTrue(root.crumbs.isEmpty)
    }

    func testParseProfilePlainAndWrapped() {
        let direct: [String: Any] = [
            "username": "ilya", "used_text": "1 ГБ", "quota_text": "20 ГБ",
            "remaining_text": "19 ГБ", "files": 3, "photos": 1, "videos": 2,
            "percent": 5.5, "quality_mode": "balanced"
        ]
        let p1 = parseCloudProfile(direct)
        XCTAssertEqual(p1.username, "ilya")
        XCTAssertEqual(p1.usedText, "1 ГБ")
        XCTAssertEqual(p1.files, 3)
        XCTAssertEqual(p1.videos, 2)
        XCTAssertEqual(p1.percent, 5.5, accuracy: 0.001)
        XCTAssertEqual(p1.qualityMode, "balanced")

        let p2 = parseCloudProfile(["profile": direct])
        XCTAssertEqual(p2.username, "ilya")
        let p3 = parseCloudProfile([:])
        XCTAssertEqual(p3.qualityMode, "original")
        XCTAssertEqual(p3.files, 0)
    }

    func testParseSharesTargetsAndLinks() {
        let given = parseCloudSharesGiven(["given": [
            ["id": 5, "rel": "Docs", "username": "anna", "display_name": "Анна", "access": "delete"]
        ]])
        XCTAssertEqual(given.first?.id, 5)
        XCTAssertEqual(given.first?.rel, "Docs")
        XCTAssertEqual(given.first?.displayName, "Анна")

        let targets = parseCloudShareTargets(["users": [
            ["username": "anna", "display_name": "Анна"],
            ["username": "boris"]
        ]])
        XCTAssertEqual(targets.map { $0.username }, ["anna", "boris"])

        let links = parseCloudShareLinks(["links": [
            ["token": "abc", "url": "https://example/abc", "access": "read", "active": true],
            ["token": "def", "url": "https://example/def", "access": "write"]
        ]])
        XCTAssertEqual(links.count, 2)
        XCTAssertTrue(links[0].active)
        XCTAssertTrue(links[1].active)
        XCTAssertFalse(links.isEmpty)
    }

    func testAccessTitles() {
        XCTAssertEqual(cloudAccessTitle("owner"), "Владелец")
        XCTAssertEqual(cloudAccessTitle("read"), "Только чтение")
        XCTAssertEqual(cloudAccessTitle("write"), "Чтение и запись")
        XCTAssertEqual(cloudAccessTitle("delete"), "Чтение, запись и удаление")
        XCTAssertEqual(cloudAccessTitle("unknown"), "Только чтение")
    }
}

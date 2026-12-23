import Foundation

// Форматирование — паритет с Android Util.kt / NotifFormat.kt / MediaViewer.kt.

let ruLocale = Locale(identifier: "ru_RU")

private let dateTimeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    f.timeZone = .current
    return f
}()

private let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "HH:mm"
    f.timeZone = .current
    return f
}()

private let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "dd.MM.yy"
    f.timeZone = .current
    return f
}()

/// Время в списке чатов: сегодня — ЧЧ:мм, иначе ДД.ММ.ГГ.
func fmtTime(_ raw: String) -> String {
    guard raw.count >= 19, let date = dateTimeFormatter.date(from: String(raw.prefix(19))) else {
        return raw.count >= 16 ? String(raw.prefix(16)) : raw
    }
    if Calendar.current.isDateInToday(date) {
        return timeFormatter.string(from: date)
    }
    return dayFormatter.string(from: date)
}

/// Время сообщения: ЧЧ:мм из "yyyy-MM-dd HH:mm:ss".
func fmtMessageTime(_ raw: String) -> String {
    guard raw.count >= 16 else { return raw }
    let start = raw.index(raw.startIndex, offsetBy: 11)
    let end = raw.index(raw.startIndex, offsetBy: 16)
    return String(raw[start..<end])
}

/// Размер файла: Б / КБ / МБ / ГБ с одним знаком после запятой.
func fmtSize(_ bytes: Int) -> String {
    let b = Double(bytes)
    if bytes >= 1024 * 1024 * 1024 {
        return String(format: "%.1f ГБ", locale: ruLocale, b / (1024.0 * 1024 * 1024))
    }
    if bytes >= 1024 * 1024 {
        return String(format: "%.1f МБ", locale: ruLocale, b / (1024.0 * 1024))
    }
    if bytes >= 1024 {
        return String(format: "%.1f КБ", locale: ruLocale, b / 1024.0)
    }
    return "\(bytes) Б"
}

/// Первая буква имени для аватара-заглушки.
func avatarLetter(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let first = trimmed.first else { return "?" }
    return String(first).uppercased()
}

/// Делает первую букву сообщения заглавной, не трогая ведущие пробелы и остальной текст.
func capitalizeMessageStart(_ text: String) -> String {
    guard let idx = text.firstIndex(where: { !$0.isWhitespace }) else { return text }
    let ch = text[idx]
    if !ch.isLowercase { return text }
    let upper = String(ch).uppercased()
    return String(text[..<idx]) + upper + String(text[text.index(after: idx)...])
}

func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
func nowSeconds() -> Int { Int(Date().timeIntervalSince1970) }

/// Имя файла видеосообщения-«кружка»: его узнают приложение и веб-версия.
func videoNoteFileName(ts: Int64 = nowMillis()) -> String { "circle-\(ts).mp4" }

/// Имя файла голосового сообщения (audio/mp4).
func voiceFileName(ts: Int64 = nowMillis()) -> String { "voice-\(ts).m4a" }

func isVideoNoteName(_ name: String) -> Bool { name.hasPrefix("circle-") }
func isVoiceName(_ name: String) -> Bool { name.hasPrefix("voice-") }

// MARK: - Уведомления (NotifFormat.kt)

func messagePreview(text: String, hasAttachments: Bool, sticker: Bool) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if !t.isEmpty { return t }
    if hasAttachments { return "Вложение" }
    if sticker { return "Стикер" }
    return "Сообщение"
}

func notificationLine(displayName: String, preview: String, isGroup: Bool) -> String {
    let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    if isGroup && !name.isEmpty { return "\(name): \(preview)" }
    return preview
}

/// "HH:mm" или "H:mm" → минуты от начала суток; nil при ошибке.
func parseHm(_ s: String) -> Int? {
    let parts = s.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 2, parts[0].count >= 1, parts[0].count <= 2, parts[1].count == 2,
          let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) else {
        return nil
    }
    return h * 60 + m
}

func inQuietHours(minuteOfDay: Int, start: String, end: String) -> Bool {
    guard let s = parseHm(start), let e = parseHm(end) else { return false }
    if s == e { return false }
    if s < e { return minuteOfDay >= s && minuteOfDay < e }
    return minuteOfDay >= s || minuteOfDay < e
}

/// Проверка, нужно ли показывать уведомление о сообщении (тихие часы, режим, упоминание).
func shouldNotifyMessage(mode: String, quietStart: String, quietEnd: String,
                         nowMinuteOfDay: Int, text: String, username: String) -> Bool {
    if mode == "mute" { return false }
    if inQuietHours(minuteOfDay: nowMinuteOfDay, start: quietStart, end: quietEnd) { return false }
    if mode == "mentions" {
        if username.isEmpty { return false }
        return text.lowercased().contains("@\(username.lowercased())")
    }
    return true
}

// MARK: - Профиль

func agoText(_ seconds: Double) -> String {
    let sec = max(0, Int(seconds))
    if sec < 60 { return "только что" }
    if sec < 3600 { return "\(sec / 60) мин назад" }
    if sec < 86400 { return "\(sec / 3600) ч назад" }
    return "\(sec / 86400) дн назад"
}

/// "MM-DD" → "DD.MM"; "YYYY-MM-DD" → "DD.MM.YYYY"; иначе как есть.
func fmtBirthday(_ md: String) -> String {
    let s = md.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = s.split(separator: "-").map(String.init)
    if parts.count == 2, parts[0].count == 2, parts[1].count == 2 {
        return "\(parts[1]).\(parts[0])"
    }
    if parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 {
        return "\(parts[2]).\(parts[1]).\(parts[0])"
    }
    return md
}

/// Проверка дня рождения в формате ММ-ДД (как на сервере: допускается и ГГГГ-ММ-ДД).
func normalizeBirthdayInput(_ input: String) -> String? {
    let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return "" }
    let parts = s.split(separator: "-").map(String.init)
    let mm: String
    let dd: String
    if parts.count == 2 {
        mm = parts[0]; dd = parts[1]
    } else if parts.count == 3, parts[0].count == 4 {
        mm = parts[1]; dd = parts[2]
    } else {
        return nil
    }
    guard mm.count == 2, dd.count == 2, let m = Int(mm), let d = Int(dd) else { return nil }
    var comps = DateComponents()
    comps.year = 2000
    comps.month = m
    comps.day = d
    guard m >= 1, m <= 12, d >= 1, Calendar(identifier: .gregorian).date(from: comps) != nil else { return nil }
    // Проверяем, что дата не «переехала» (например, 02-30).
    let cal = Calendar(identifier: .gregorian)
    guard let date = cal.date(from: comps) else { return nil }
    let back = cal.dateComponents([.month, .day], from: date)
    guard back.month == m, back.day == d else { return nil }
    return String(format: "%02d-%02d", m, d)
}

// MARK: - Медиа и календарь

/// Время медиа: "мм:сс" или "ч:мм:сс".
func formatMediaTime(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%d:%02d", m, s)
}

/// "2026-12-21" → "21.12.2026".
func fmtDateRu(_ iso: String) -> String {
    let parts = iso.split(separator: "-").map(String.init)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return iso }
    return "\(parts[2]).\(parts[1]).\(parts[0])"
}

let RU_MONTHS_NOMINATIVE = [
    "Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
    "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"
]

let RU_MONTHS_GENITIVE = [
    "января", "февраля", "марта", "апреля", "мая", "июня",
    "июля", "августа", "сентября", "октября", "ноября", "декабря"
]

/// Русское название месяца: "2026-12" → "Декабрь 2026".
func monthTitle(_ yyyymm: String) -> String {
    let parts = yyyymm.split(separator: "-").map(String.init)
    guard parts.count >= 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return yyyymm }
    return "\(RU_MONTHS_NOMINATIVE[m - 1]) \(y)"
}

/// Сдвиг месяца "YYYY-MM" на delta месяцев.
func shiftMonth(_ yyyymm: String, by delta: Int) -> String {
    let parts = yyyymm.split(separator: "-").map(String.init)
    guard parts.count >= 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return yyyymm }
    let total = y * 12 + (m - 1) + delta
    let ny = total / 12
    let nm = total % 12 + 1
    return String(format: "%04d-%02d", ny, nm)
}

/// Сегодняшний месяц "YYYY-MM" в локальном времени.
func currentMonthString(_ date: Date = Date()) -> String {
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
    return String(format: "%04d-%02d", c.year ?? 2026, c.month ?? 1)
}

func todayIsoString(_ date: Date = Date()) -> String {
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
}

/// Клетки сетки месяца для календаря: nil — пустые клетки до первого дня (неделя с понедельника).
func calendarGridCells(month yyyymm: String) -> [String?] {
    let parts = yyyymm.split(separator: "-").map(String.init)
    guard parts.count >= 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return [] }
    var cal = Calendar(identifier: .gregorian)
    cal.firstWeekday = 2 // понедельник
    var comps = DateComponents()
    comps.year = y
    comps.month = m
    comps.day = 1
    guard let firstDate = cal.date(from: comps),
          let range = cal.range(of: .day, in: .month, for: firstDate) else { return [] }
    let weekday = cal.component(.weekday, from: firstDate) // 1 = вс, 2 = пн, ...
    let leading = (weekday + 5) % 7 // пн → 0, вт → 1, ... вс → 6
    var cells: [String?] = Array(repeating: nil, count: leading)
    for day in range {
        cells.append(String(format: "%04d-%02d-%02d", y, m, day))
    }
    while cells.count % 7 != 0 { cells.append(nil) }
    return cells
}

/// Определяет MIME изображения по magic bytes (для аватаров и фото из PhotosPicker).
func detectImageMime(_ data: Data) -> String? {
    let bytes = [UInt8](data.prefix(16))
    if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF { return "image/jpeg" }
    if bytes.count >= 8, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 { return "image/png" }
    if bytes.count >= 6 {
        let gif = String(bytes: bytes[0..<6], encoding: .ascii)
        if gif == "GIF87a" || gif == "GIF89a" { return "image/gif" }
    }
    if bytes.count >= 12 {
        let riff = String(bytes: bytes[0..<4], encoding: .ascii)
        let webp = String(bytes: bytes[8..<12], encoding: .ascii)
        if riff == "RIFF" && webp == "WEBP" { return "image/webp" }
    }
    return nil
}

func fileExtension(forMime mime: String) -> String {
    switch mime {
    case "image/jpeg": return "jpg"
    case "image/png": return "png"
    case "image/gif": return "gif"
    case "image/webp": return "webp"
    case "video/mp4": return "mp4"
    case "video/quicktime": return "mov"
    case "video/webm": return "webm"
    case "audio/mp4", "audio/x-m4a": return "m4a"
    case "application/pdf": return "pdf"
    default: return "bin"
    }
}

/// Безопасное имя файла (как в Android/вебе: убираем запрещённые символы).
func safeFileName(_ name: String) -> String {
    let bad = CharacterSet(charactersIn: "\\/:*?\"<>|\r\n")
    let cleaned = name.components(separatedBy: bad).joined(separator: "_").trimmingCharacters(in: .whitespaces)
    return cleaned.isEmpty ? "file" : cleaned
}

import Foundation

// Категории эмодзи — тот же список, что в Android (StickerPanel.kt) и веб-версии.

struct StickerCategory: Identifiable {
    let key: String
    let emoji: String
    let emojis: [String]
    var id: String { key }
}

let STICKER_CATS: [StickerCategory] = [
    StickerCategory(key: "smile", emoji: "😀", emojis: [
        "😀","😃","😄","😁","😆","😅","😂","🤣","😊","😇","🙂","🙃","😉","😌","😍","🥰","😘","😗","😙","😚",
        "😋","😛","😝","😜","🤪","🤨","🧐","🤓","😎","🥳","😏","😒","😞","😔","😟","😕","🙁","☹️","😣","😖",
        "😫","😩","🥺","😢","😭","😤","😠","😡","🤬","🤯","😳","🥵","🥶","😱","😨","😰","😥","😓","🤗","🤔",
        "🤭","🤫","🤥","😶","😐","😑","😬","🙄","😯","😦","😧","😮","😲","🥱","😴","🤤","😪","😵","🤐","🥴",
        "🤢","🤮","🤧","😷","🤒","🤕"
    ]),
    StickerCategory(key: "gesture", emoji: "👍", emojis: [
        "👍","👎","👌","🤌","🤏","✌️","🤞","🤟","🤘","🤙","👈","👉","👆","👇","☝️","👋","🤚","🖐️","✋","🖖",
        "👏","🙌","👐","🤲","🤝","🙏","💪","🦾","✍️","🫶","👊","✊","🤛","🤜"
    ]),
    StickerCategory(key: "love", emoji: "❤️", emojis: [
        "❤️","🧡","💛","💚","💙","💜","🖤","🤍","🤎","💔","❣️","💕","💞","💓","💗","💖","💘","💝","💟","♥️",
        "💋","💌","🫂","🌹"
    ]),
    StickerCategory(key: "animals", emoji: "🐶", emojis: [
        "🐶","🐱","🐭","🐹","🐰","🦊","🐻","🐼","🐨","🐯","🦁","🐮","🐷","🐸","🐵","🙈","🙉","🙊","🐔","🐧",
        "🐦","🐤","🦄","🐝","🦋","🐌","🐞","🐢","🐍","🐙","🦀","🐬","🐳","🦈","🐊","🦖"
    ]),
    StickerCategory(key: "food", emoji: "🍔", emojis: [
        "🍏","🍎","🍐","🍊","🍋","🍌","🍉","🍇","🍓","🫐","🍈","🍒","🍑","🥭","🍍","🥥","🥝","🍅","🥑","🍆",
        "🥦","🌽","🍞","🧀","🍔","🍟","🍕","🌭","🌮","🍣","🍜","🍩","🍪","🎂","🍫","🍿","☕","🍺"
    ]),
    StickerCategory(key: "party", emoji: "🎉", emojis: [
        "🎉","🎊","🎈","🎁","🎂","🍾","🥳","🎆","🎇","✨","⭐","🌟","💫","🔥","💥","❄️","🌈","☀️","🌙","⚡",
        "💎","🏆","🥇","🏅","🎵","🎶","🎸","🎮","⚽","🏀","🏆"
    ])
]

func builtinStickerGroupKeys() -> [String] {
    STICKER_CATS.map { "cat:\($0.key)" }
}

/// Нормализация порядка групп: сохраняем валидные ключи, новые наборы (в т.ч. с другого
/// устройства) ставим в начало — самые свежие (больший position) выше, — затем недостающие
/// встроенные категории. Результат сохраняется локально.
func normalizeStickerOrder(current: [String], packs: [StickerPack]) -> [String] {
    let builtin = builtinStickerGroupKeys()
    let valid = Set(builtin + packs.map { "pack:\($0.id)" })
    var saved: [String] = []
    for key in current where valid.contains(key) && !saved.contains(key) {
        saved.append(key)
    }
    let missingPacks = packs
        .filter { !saved.contains("pack:\($0.id)") }
        .sorted { $0.position > $1.position }
        .map { "pack:\($0.id)" }
    let missingBuiltins = builtin.filter { !saved.contains($0) }
    // Новые наборы → сохранённые наборы → сохранённые категории → недостающие встроенные.
    // Наборы всегда выше категорий, как в Android/вебе.
    var out: [String] = []
    let savedPacks = saved.filter { $0.hasPrefix("pack:") }
    for key in missingPacks + savedPacks + saved + missingBuiltins where !out.contains(key) {
        out.append(key)
    }
    return out
}

/// Перемещение группы (включая встроенные категории) влево (delta = -1) или вправо (+1).
func moveStickerGroup(order: [String], key: String, delta: Int) -> [String] {
    guard let idx = order.firstIndex(of: key) else { return order }
    let to = min(max(0, idx + delta), order.count - 1)
    if to == idx { return order }
    var list = order
    let item = list.remove(at: idx)
    list.insert(item, at: to)
    return list
}

/// Новый набор — в начало списка групп.
func prependStickerPack(order: [String], packId: Int) -> [String] {
    let key = "pack:\(packId)"
    return [key] + order.filter { $0 != key }
}

func stickerGroupTitle(_ key: String, packs: [StickerPack]) -> String {
    if key.hasPrefix("cat:") {
        switch String(key.dropFirst(4)) {
        case "smile": return "Смайлы"
        case "gesture": return "Жесты"
        case "love": return "Любовь"
        case "animals": return "Животные"
        case "food": return "Еда"
        case "party": return "Праздник"
        default: return "Стикеры и смайлики"
        }
    }
    if key.hasPrefix("pack:"), let id = Int(key.dropFirst(5)),
       let pk = packs.first(where: { $0.id == id }) {
        return pk.title.isEmpty ? "Мои стикеры" : pk.title
    }
    return "Стикеры и смайлики"
}

func stickerGroupEmoji(_ key: String) -> String {
    if key.hasPrefix("cat:"), let c = STICKER_CATS.first(where: { $0.key == String(key.dropFirst(4)) }) {
        return c.emoji
    }
    return "🧩"
}

/// Токен набора из текста сообщения со ссылкой «/messenger/?stickers=<token>».
func stickerShareToken(from text: String) -> String? {
    guard let r = text.range(of: "/messenger/\\?stickers=([a-f0-9]{8,64})", options: .regularExpression) else {
        return nil
    }
    let match = String(text[r])
    guard let eq = match.range(of: "stickers=") else { return nil }
    return String(match[eq.upperBound...])
}

/// Полная HTTPS-ссылка для шаринга набора.
func fullStickerShareLink(_ link: String) -> String {
    if link.hasPrefix("https://") { return link }
    if link.hasPrefix("/") { return BASE_URL + link }
    return BASE_URL + "/" + link
}

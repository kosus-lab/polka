import AppKit

/// Что изменилось: плашка после обновления. К каждому выпуску добавляй сюда запись первой в списке
enum News {
    static let all: [(version: String, items: [String])] = [
        ("1.1.2", [
            L("Теперь щелчок по пустому месту можно отключить, если \(appName) закрывается случайно: правая кнопка по пустому месту → «Закрывать щелчком по пустому месту».", "Тепер клацання по порожньому місцю можна вимкнути, якщо \(appName) закривається випадково: права кнопка по порожньому місцю → «Закривати клацанням по порожньому місцю».", "If \(appName) closes when you don’t want it to, you can now turn off closing with a click: right-click an empty spot → “Close by Clicking an Empty Spot”."),
            L("После каждого обновления здесь будет написано, что изменилось.", "Після кожного оновлення тут буде написано, що змінилося.", "After every update, this note will tell you what has changed."),
        ]),
    ]
    /// Версия, про которую человек уже прочитал
    static var seen: String? { get { prefs.string(forKey: "news") } set { prefs.set(newValue, forKey: "news") } }
    /// Что показать при запуске. Первая установка - ничего: рассказывать об изменениях некому
    static func unread(first: Bool) -> [String] {
        if first { seen = appVersion; return [] }
        guard let s = seen else { return latest }
        return Array(all.filter { Update.newer($0.version, than: s) }.flatMap(\.items).prefix(6))
    }
    static var latest: [String] { all.first?.items ?? [] }
    static var title: String { L("Что изменилось в \(appName) \(appVersion)", "Що змінилося в \(appName) \(appVersion)", "What’s new in \(appName) \(appVersion)") }
}

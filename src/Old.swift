import Foundation
import SQLite3

/// Язык подписей: русский, украинский, для остальных английский
let lang = String((Locale.preferredLanguages.first ?? "en").prefix(2))
func L(_ ru: String, _ uk: String, _ en: String) -> String { lang == "ru" ? ru : lang == "uk" ? uk : en }

/// Раскладка настоящего Launchpad: macOS 26 его убрала, но база осталась на диске. Только чтение, с копии
enum Old {
    struct App { let title, bundle: String }
    enum Item { case app(App), folder(String, [App]) }

    static var path: String? {
        if let p = ProcessInfo.processInfo.environment["LAUNCHPAD_DB"] { return p }   // для проверок
        var b = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(_CS_DARWIN_USER_DIR, &b, b.count) > 0 else { return nil }
        return String(cString: b) + "com.apple.dock.launchpad/db/db"
    }
    static func pages() -> [[Item]] {
        let fm = FileManager.default
        guard let src = path, fm.fileExists(atPath: src) else { return [] }
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        guard (try? fm.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return [] }
        defer { try? fm.removeItem(at: dir) }
        for s in ["", "-wal", "-shm"] { try? fm.copyItem(atPath: src + s, toPath: dir.path + "/db" + s) }
        var db: OpaquePointer?
        guard sqlite3_open_v2(dir.path + "/db", &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { sqlite3_close(db); return [] }
        defer { sqlite3_close(db) }

        func rows(_ sql: String, _ id: Int64) -> [(Int64, Int, String, String, String)] {
            var q: OpaquePointer?, out: [(Int64, Int, String, String, String)] = []
            guard sqlite3_prepare_v2(db, sql, -1, &q, nil) == SQLITE_OK else { return [] }
            defer { sqlite3_finalize(q) }
            sqlite3_bind_int64(q, 1, id)
            let s = { (i: Int32) in sqlite3_column_text(q, i).map { String(cString: $0) } ?? "" }
            while sqlite3_step(q) == SQLITE_ROW { out.append((sqlite3_column_int64(q, 0), Int(sqlite3_column_int(q, 1)), s(2), s(3), s(4))) }
            return out
        }
        // type: 1 корень, 2 папка, 3 страница, 4 программа. HOLDINGPAGE - служебная, на экране её не было
        let kids = "select i.rowid, i.type, coalesce(a.title, g.title, ''), coalesce(a.bundleid, ''), coalesce(i.uuid, '') from items i left join apps a on a.item_id = i.rowid left join groups g on g.item_id = i.rowid where i.parent_id = ? order by i.ordering"
        let root = rows("select cast(value as integer), 0, '', '', '' from dbinfo where key = 'launchpad_root' and ?1 = ?1", 0).first?.0 ?? 1
        let inside = { (id: Int64) in rows(kids, id).filter { $0.1 == 3 && !$0.4.hasPrefix("HOLDINGPAGE") }.map { rows(kids, $0.0) } }
        return inside(root).map { p in p.compactMap { r in
            if r.1 == 4 { return .app(App(title: r.2, bundle: r.3)) }
            if r.1 == 2 { return .folder(r.2, inside(r.0).joined().filter { $0.1 == 4 }.map { App(title: $0.2, bundle: $0.3) }) }
            return nil
        } }.filter { !$0.isEmpty }
    }
}

import AppKit

struct Slot: Codable, Identifiable, Equatable { var id: String; var folder: String?; var items: [String] }
struct Saved: Codable { var pages: [[Slot]]; var homes: [String: String]; var keys: [String: String]; var hidden: Set<String>? }

var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Polka"
let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

/// Где что стоит на экране: по этой сетке и рисуем, и ловим мышь
struct Grid {
    var size = CGSize(width: 1440, height: 900), dock: CGFloat = 80
    static let cols = 7, rows = 5, page = 35
    var side: CGFloat { size.width * 0.075 }
    var top: CGFloat { max(92, size.height * 0.105) }
    var cell: CGSize { CGSize(width: (size.width - side * 2) / 7, height: (size.height - top - dock - 44) / 5) }
    var icon: CGFloat { min(cell.width * 0.66, cell.height * 0.72, 170) }
    var font: CGFloat { min(22, max(13, icon * 0.155)) }
    func center(_ i: Int) -> CGPoint { CGPoint(x: side + cell.width * (CGFloat(i % 7) + 0.5), y: top + cell.height * (CGFloat(i / 7) + 0.5)) }
    func index(_ p: CGPoint) -> Int {
        let c = min(6, max(0, Int((p.x - side) / cell.width))), r = min(4, max(0, Int((p.y - top) / cell.height)))
        return r * 7 + c
    }
    func onIcon(_ p: CGPoint, _ c: CGPoint) -> Bool { abs(p.x - c.x) < icon * 0.62 && abs(p.y - c.y) < cell.height * 0.47 }
    // Открытая папка
    func panel(_ n: Int) -> CGRect {
        let c = CGFloat(min(7, max(4, n))), r = CGFloat(max(1, (min(n, 35) + 6) / 7))
        let w = c * cell.width + 40, h = r * cell.height + 40
        return CGRect(x: (size.width - w) / 2, y: max(top + 34, (size.height - dock - h) / 2 + 20), width: w, height: h)
    }
    func inner(_ i: Int, _ n: Int) -> CGPoint {
        let p = panel(n), c = min(7, max(4, n))
        return CGPoint(x: p.minX + 20 + cell.width * (CGFloat(i % c) + 0.5), y: p.minY + 20 + cell.height * (CGFloat(i / c) + 0.5))
    }
    func innerIndex(_ p: CGPoint, _ n: Int) -> Int {
        let b = panel(n), c = min(7, max(4, n))
        return min(n - 1, max(0, Int((p.y - b.minY - 20) / cell.height)) * c + min(c - 1, max(0, Int((p.x - b.minX - 20) / cell.width))))
    }
}


final class Model {
    var pages: [[Slot]] = []
    var apps: [String: App] = [:]
    var page = 0
    var open: String?
    var query = "" { didSet { if query != oldValue { pick = query.isEmpty ? nil : 0; if !query.isEmpty { open = nil }; found = search(); board?.sync() } } }
    var found: [App] = []
    var pick: Int? { didSet { if pick != oldValue { board?.marks() } } }
    var pressed: String? { didSet { if pressed != oldValue { board?.marks() } } }
    var shown = false
    var grid = Grid()
    var drag: Slot?
    var merge: String?
    weak var board: Board?
    private var at = CGPoint.zero
    /// Изменить раскладку и плавно показать результат
    private func moving(_ f: () -> Void) { f(); board?.sync(animated: true) }
    var close: () -> Void = {}
    /// Закрывать сетку щелчком по пустому месту, как в старом Launchpad
    static var blank: Bool { get { prefs.object(forKey: "blank") as? Bool ?? true } set { prefs.set(newValue, forKey: "blank") } }
    private var homes: [String: String] = [:], keys: [String: String] = [:]
    /// Скрытые из сетки программы (по key), поиск их находит
    private(set) var hidden = Set<String>()
    private let file: URL = {
        let d = URL(fileURLWithPath: ProcessInfo.processInfo.environment["LAUNCHPAD_DIR"] ?? NSHomeDirectory() + "/Library/Application Support/" + appName)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("layout.json")
    }()

    init() {
        if let d = try? Data(contentsOf: file) {
            if let s = try? JSONDecoder().decode(Saved.self, from: d) { pages = s.pages; homes = s.homes; keys = s.keys; hidden = s.hidden ?? [] }
            else { try? d.write(to: file.appendingPathExtension("broken")) }
        }
        place(Scan.all())
    }

    // MARK: программы
    private var scanning = false
    func rescan() {
        if scanning { return }; scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let a = Scan.all()
            DispatchQueue.main.async {
                self.scanning = false
                if self.drag == nil, Set(a.keys) != Set(self.apps.keys) { self.moving { self.place(a) } }
            }
        }
    }
    /// Сверяет раскладку с диском: пропавшие убирает, переехавшие оставляет на месте, новые добавляет
    func place(_ now: [String: App]) {
        if now.isEmpty { return }
        apps = now
        if pages.isEmpty { seed() }
        let placed = Set(pages.joined().flatMap(\.items)), now = now.filter { !hidden.contains($0.value.key) }
        var fresh = now.values.filter { !placed.contains($0.path) }
        for p in pages.indices { for s in pages[p].indices {
            pages[p][s].items = pages[p][s].items.compactMap { x in
                if now[x] != nil { return x }
                if let k = keys[x], let i = fresh.firstIndex(where: { $0.key == k }) { return fresh.remove(at: i).path }
                if pages[p][s].folder != nil, let k = keys[x] { homes[k] = pages[p][s].id }
                return nil
            }
        } }
        for a in fresh.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
            if let (p, s) = homes[a.key].flatMap(find) ?? home(a) { pages[p][s].items.append(a.path) }
            else { append(Slot(id: a.path, folder: nil, items: [a.path])) }
        }
        tidy(); save()
    }
    /// Куда поставить новую программу: игры Steam - к играм, программы из своей папки - вместе
    private func home(_ a: App) -> (Int, Int)? {
        let root = Scan.extra.keys.first { a.path.hasPrefix($0 + "/") }
        if root == nil && !a.steam { return nil }
        let own = { (x: String) in root.map { x.hasPrefix($0 + "/") } ?? (self.apps[x]?.steam ?? false) }
        if let f = pages.joined().first(where: { $0.folder != nil && $0.items.contains(where: own) }) { return find(f.id) }
        let names = root.map { [Scan.extra[$0]!] } ?? ["Игры", "Ігри", "Games"]
        if let f = pages.joined().first(where: { $0.folder.map(names.contains) ?? false }) { return find(f.id) }
        guard root != nil else { return nil }
        append(Slot(id: "f:" + UUID().uuidString, folder: names[0], items: [])); return (pages.count - 1, pages[pages.count - 1].count - 1)
    }
    private func append(_ s: Slot) { if pages.isEmpty || pages[pages.count - 1].count >= Grid.page { pages.append([]) }; pages[pages.count - 1].append(s) }

    /// Сколько нашлось в старом Launchpad: страниц, папок, программ. nil - раскладка уже была своя
    private(set) var restored: (pages: Int, folders: Int, apps: Int)?
    private func seed() {
        let old = Old.pages(); restored = (0, 0, 0)
        if old.isEmpty {   // старого Launchpad нет: утилиты в папку, остальное по алфавиту
            let u = apps.values.filter { $0.path.hasPrefix("/System/Applications/Utilities/") }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if u.count > 1 { pages = [[Slot(id: "f:" + UUID().uuidString, folder: L("Другие", "Інші", "Other"), items: u.map(\.path))]] }
            return
        }
        var left = apps
        func take(_ e: Old.App) -> String? {
            func rank(_ a: App) -> Int { a.bundle == e.bundle ? (a.name == e.title ? 0 : 1) : a.name == e.title || a.file == e.title ? 2 : 9 }
            guard let hit = left.values.filter({ rank($0) < 9 }).min(by: { (rank($0), $0.path) < (rank($1), $1.path) }) else { return nil }
            left[hit.path] = nil; return hit.path
        }
        pages = old.map { $0.compactMap { e in
            switch e {
            case .app(let a): return take(a).map { Slot(id: $0, folder: nil, items: [$0]) }
            case .folder(let n, let l): return Slot(id: "f:" + UUID().uuidString, folder: n.isEmpty ? L("Без названия", "Без назви", "Untitled") : n, items: l.compactMap(take))
            }
        }.filter { !$0.items.isEmpty } }.filter { !$0.isEmpty }
        restored = (pages.count, pages.joined().filter { $0.folder != nil }.count, pages.joined().flatMap(\.items).count)
    }
    /// Заново взять раскладку старого Launchpad; нынешняя остаётся рядом в layout.json.before
    func restoreOld() {
        let b = file.appendingPathExtension("before"); try? FileManager.default.removeItem(at: b); try? FileManager.default.copyItem(at: file, to: b)
        pages = []; homes = [:]; page = 0; place(apps); board?.sync()
    }

    func save() {
        keys = apps.mapValues(\.key)
        if let d = try? JSONEncoder().encode(Saved(pages: pages, homes: homes, keys: keys, hidden: hidden)) { try? d.write(to: file, options: .atomic) }
    }
    /// Лишнее со страницы переходит на следующую, пустые папки и страницы исчезают
    func tidy(keepEmpty: Bool = false) {
        for p in pages.indices {
            pages[p].removeAll { $0.items.isEmpty }
            for s in pages[p].indices where pages[p][s].folder == nil { pages[p][s].id = pages[p][s].items[0] }
        }
        spill()
        if !keepEmpty { pages.removeAll(where: \.isEmpty); if page >= pages.count { go(max(0, pages.count - 1)) } }
    }
    private func spill() {
        var p = 0
        while p < pages.count {
            while pages[p].count > Grid.page { let x = pages[p].removeLast(); if p + 1 == pages.count { pages.append([]) }; pages[p + 1].insert(x, at: 0) }
            p += 1
        }
    }
    func find(_ id: String) -> (Int, Int)? { for p in pages.indices { if let s = pages[p].firstIndex(where: { $0.id == id }) { return (p, s) } }; return nil }
    var folder: Slot? { open.flatMap(find).map { pages[$0.0][$0.1] } }

    func search() -> [App] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return [] }
        var f: [String: String] = [:]
        for s in pages.joined() { if let n = s.folder { for i in s.items { f[i] = n } } }
        var hits: [(app: App, n: Int)] = []
        for a in apps.values { let n = Find.score(a, query, folder: f[a.path] ?? ""); if n > 0 { hits.append((a, n)) } }
        if hits.contains(where: { $0.n >= 65 }) { hits.removeAll { $0.n <= 20 } }   // догадки нужны, только когда точного нет
        hits.sort { x, y in x.n != y.n ? x.n > y.n : x.app.name.localizedStandardCompare(y.app.name) == .orderedAscending }
        return hits.prefix(Grid.page).map { $0.app }
    }

    func title(_ s: Slot) -> String { s.folder ?? apps[s.items.first ?? ""]?.name ?? "" }

    // MARK: действия
    func go(_ p: Int) {
        let p = min(max(0, p), max(0, pages.count - 1))
        if p != page { page = p; if pick != nil, query.isEmpty { pick = 0 } }
        board?.settle()
    }
    func launch(_ path: String) {
        close()
        let c = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: c) { _, e in
            if let e { DispatchQueue.main.async { let a = NSAlert(error: e); NSApp.activate(ignoringOtherApps: true); a.runModal() } }
        }
    }
    func press(_ s: Slot) { if s.folder != nil { moving { open = s.id; pick = nil } } else { launch(s.items[0]) } }
    func rename(_ id: String, _ n: String) { if let (p, s) = find(id) { let t = n.trimmingCharacters(in: .whitespaces); if !t.isEmpty, pages[p][s].folder != t { pages[p][s].folder = t; save(); board?.sync() } } }
    func dissolve(_ id: String) {
        guard let (p, s) = find(id) else { return }
        moving { let x = pages[p].remove(at: s); pages[p].insert(contentsOf: x.items.map { Slot(id: $0, folder: nil, items: [$0]) }, at: s); open = nil; tidy() }; save()
    }
    func takeOut(_ path: String) {
        guard let o = open, let (p, s) = find(o) else { return }
        moving { pages[p][s].items.removeAll { $0 == path }; pages[p].insert(Slot(id: path, folder: nil, items: [path]), at: s + 1); unwrap(o); if find(o) == nil { open = nil }; tidy() }; save()
    }
    func isHidden(_ path: String) -> Bool { apps[path].map { hidden.contains($0.key) } ?? false }
    var hiddenApps: [App] { apps.values.filter { hidden.contains($0.key) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    /// Скрытая программа при возврате встаёт в свою папку, а если её нет - в конец
    func hide(_ path: String, _ on: Bool) {
        guard let k = apps[path]?.key else { return }
        if on { hidden.insert(k) } else { hidden.remove(k) }
        moving { place(apps); if let o = open, find(o) == nil { open = nil } }
    }
    private func unwrap(_ id: String) { if let (p, s) = find(id), pages[p][s].items.count == 1 { let x = pages[p][s].items[0]; pages[p][s] = Slot(id: x, folder: nil, items: [x]) } }

    /// Что под мышью
    func hit(_ p: CGPoint) -> Slot? {
        let one = { (x: String) in Slot(id: x, folder: nil, items: [x]) }
        if !query.isEmpty { let i = grid.index(p); return i < found.count && grid.onIcon(p, grid.center(i)) ? one(found[i].path) : nil }
        if let f = folder { let n = f.items.count, i = grid.innerIndex(p, n); return i >= 0 && grid.onIcon(p, grid.inner(i, n)) ? one(f.items[i]) : nil }
        guard pages.indices.contains(page) else { return nil }
        let i = grid.index(p); return i < pages[page].count && grid.onIcon(p, grid.center(i)) ? pages[page][i] : nil
    }

    func arrow(_ dx: Int, _ dy: Int) {
        let n: Int, c: Int
        if !query.isEmpty { n = found.count; c = 7 } else if let f = folder { n = f.items.count; c = min(7, max(4, n)) } else { n = pages.indices.contains(page) ? pages[page].count : 0; c = 7 }
        if n == 0 { return }
        guard let i = pick else { pick = 0; return }
        if query.isEmpty, open == nil {
            if dx > 0, i % 7 == 6 || i == n - 1, page + 1 < pages.count { go(page + 1); pick = min(i / 7 * 7, pages[page].count - 1); return }
            if dx < 0, i % 7 == 0, page > 0 { go(page - 1); pick = min(i / 7 * 7 + 6, pages[page].count - 1); return }
        }
        let t = i + dx + dy * c
        if (0..<n).contains(t) { pick = t }
    }
    func enter() {
        if !query.isEmpty { if let i = pick, i < found.count { launch(found[i].path) } }
        else if let i = pick { if let f = folder { if i < f.items.count { launch(f.items[i]) } } else if i < pages[page].count { press(pages[page][i]); if open != nil { pick = 0 } } }
    }
    func escape() {
        if drag != nil { return }
        if !query.isEmpty { query = "" } else if open != nil { moving { open = nil }; pick = nil } else { close() }
        board?.focusSearch()
    }

    // MARK: перетаскивание
    private enum Aim: Equatable { case none, move(Int), merge(String), flip(Int), leave, inside(Int) }
    private var aim = Aim.none, timer: Timer?, start: CGPoint?, sliding = false

    func dragChanged(_ p: CGPoint, _ began: CGPoint) {
        if start == nil { start = began; pressed = hit(began)?.id; sliding = false }
        let far = hypot(p.x - began.x, p.y - began.y) > 7
        if drag == nil, far, query.isEmpty {
            if !sliding, let s = hit(began) { moving { drag = s; pick = nil }; pressed = nil }
            else if open == nil { sliding = true; slide(p.x - began.x) }
        } else if far, drag == nil { pressed = nil }
        if drag != nil { at = p; board?.carry(p); think(p) }
    }
    func slide(_ d: CGFloat) {
        let edge = (page == 0 && d > 0) || (page == pages.count - 1 && d < 0)
        board?.slide(-CGFloat(page) * grid.size.width + (edge ? d * 0.25 : d))
    }
    func settle(_ d: CGFloat, _ speed: CGFloat = 0) {
        let w = grid.size.width
        var k = 0
        if d < -w * 0.12 || speed < -9 { k = 1 } else if d > w * 0.12 || speed > 9 { k = -1 }
        go(page + k)
    }
    func dragEnded(_ p: CGPoint, _ began: CGPoint) {
        defer { start = nil; pressed = nil }
        if drag != nil { drop(); return }
        if sliding { settle(p.x - began.x); return }
        if hypot(p.x - began.x, p.y - began.y) > 7 { return }
        if let s = hit(p) { press(s) }
        else if let f = folder { if !grid.panel(f.items.count).contains(p) { moving { open = nil }; board?.focusSearch() } }
        else if Model.blank { close() } else { board?.focusSearch() }
    }

    private func think(_ p: CGPoint) {
        guard let d = drag else { return }
        var a = Aim.none
        if let f = folder {
            let b = grid.panel(f.items.count).insetBy(dx: -10, dy: -10)
            a = b.contains(p) ? .inside(grid.innerIndex(p, f.items.count)) : .leave
        } else if p.x < 34 { a = .flip(-1) } else if p.x > grid.size.width - 34 { a = .flip(1) }
        else if pages.indices.contains(page) {
            let i = grid.index(p), c = grid.center(i)
            if i < pages[page].count, pages[page][i].id != d.id, d.folder == nil, abs(p.x - c.x) < grid.icon * 0.36, abs(p.y - c.y) < grid.icon * 0.42 { a = .merge(pages[page][i].id) } else { a = .move(i) }
        }
        if a == aim { return }
        aim = a; timer?.invalidate()
        if merge != nil { moving { merge = nil } }
        let wait: Double
        switch a { case .none: return; case .move, .inside: wait = 0.13; case .merge: wait = 0.3; case .flip: wait = 0.55; case .leave: wait = 0.25 }
        timer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in self?.act() }
    }
    private func act() {
        guard let d = drag else { return }
        switch aim {
        case .none: break
        case .move(let i): put(d, page, i)
        case .merge(let id): moving { merge = id }
        case .inside(let i):
            guard let o = open, let (p, s) = find(o), let j = pages[p][s].items.firstIndex(of: d.id), i != j, i >= 0 else { return }
            moving { let x = pages[p][s].items.remove(at: j); pages[p][s].items.insert(x, at: min(i, pages[p][s].items.count)) }
        case .leave:
            guard let o = open, let (p, s) = find(o) else { return }
            moving {
                pages[p][s].items.removeAll { $0 == d.id }
                if pages[p][s].items.isEmpty { pages[p].remove(at: s) } else { unwrap(o) }
                open = nil
                pages[p].insert(d, at: min(s + 1, pages[p].count)); spill()
            }
            aim = .none; think(at)
        case .flip(let k):
            if page + k == pages.count, pages[page].count > 1 { pages.append([]) }
            if pages.indices.contains(page + k) { go(page + k) }
            aim = .none; think(at)
        }
    }
    private func put(_ d: Slot, _ p: Int, _ i: Int) {
        guard let (a, b) = find(d.id), pages.indices.contains(p) else { return }
        if a == p, b == min(i, pages[p].count - 1) { return }
        moving { let x = pages[a].remove(at: b); pages[p].insert(x, at: min(i, pages[p].count)); spill() }
    }
    private func drop() {
        timer?.invalidate()
        if let d = drag {
            moving {
                if let m = merge, let (p, s) = find(m), let (a, b) = find(d.id) {
                    if pages[p][s].folder == nil {
                        let first = pages[p][s].items[0], c = apps[first]?.category ?? ""
                        let name: String = !c.isEmpty && c == apps[d.id]?.category ? c.split(separator: " ")[0].prefix(1).uppercased() + c.split(separator: " ")[0].dropFirst() : L("Новая папка", "Нова папка", "New Folder")
                        pages[p][s] = Slot(id: "f:" + UUID().uuidString, folder: name, items: [first, d.id])
                    } else { pages[p][s].items.append(d.id) }
                    pages[a].remove(at: b)
                } else if case .move(let i) = aim { put(d, page, i) } else if case .inside = aim { act() } else if case .leave = aim { act() }
                merge = nil; drag = nil; tidy()
            }
        }
        aim = .none; save(); go(page); board?.focusSearch()
    }
}

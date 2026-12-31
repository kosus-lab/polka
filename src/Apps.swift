import AppKit

struct App { let path, name, file, key, bundle, category, tags: String; let steam: Bool; var words: [String] = []; var sounds: [String] = [] }

enum Scan {
    /// Свои папки с программами: defaults write <id> extra -dict "/путь" "Название папки в сетке"
    static let extra = UserDefaults.standard.dictionary(forKey: "extra") as? [String: String] ?? [:]
    static let roots = ProcessInfo.processInfo.environment["LAUNCHPAD_ROOTS"].map { $0.components(separatedBy: ":") } ?? ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] + extra.keys.sorted()
    static let categories = ["games": ["игры", "ігри", "games"], "music": ["музыка", "музика", "music"], "developer-tools": ["разработка", "розробка", "developer code код"], "productivity": ["работа", "робота", "productivity"], "graphics-design": ["графика", "графіка", "design дизайн"], "photography": ["фото", "фото", "photo"], "video": ["видео", "відео", "video"], "social-networking": ["общение", "спілкування", "social соцсети соцмережі"], "utilities": ["утилиты", "утиліти", "utilities"], "finance": ["финансы", "фінанси", "finance"], "education": ["учёба", "навчання", "education"], "business": ["бизнес", "бізнес", "business"], "entertainment": ["развлечения", "розваги", "entertainment"], "news": ["новости", "новини", "news"], "reference": ["справочник", "довідник", "reference"], "weather": ["погода", "погода", "weather"]]

    static func all() -> [String: App] {
        var out: [String: App] = [:], seen = Set<String>()
        func walk(_ dir: String, _ depth: Int) {
            for f in ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted() where !f.hasPrefix(".") {
                let p = dir + "/" + f
                if f.hasSuffix(".app") {
                    guard let a = read(p), seen.insert(a.key).inserted else { continue }
                    out[p] = a
                } else if depth < 2, (try? FileManager.default.attributesOfItem(atPath: p)[.type] as? FileAttributeType) == .typeDirectory { walk(p, depth + 1) }
            }
        }
        roots.forEach { walk($0, 0) }
        return out
    }

    static func read(_ p: String) -> App? {
        let i = NSDictionary(contentsOfFile: p + "/Contents/Info.plist") as? [String: Any] ?? [:]
        let b = i["CFBundleIdentifier"] as? String ?? ""
        if b == Bundle.main.bundleIdentifier || b == "com.apple.apps.launcher" { return nil }
        if let x = i["LSBackgroundOnly"], "\(x)" == "1" || "\(x)" == "true" { return nil }
        let clean = { (s: String) in (s.hasSuffix(".app") ? String(s.dropLast(4)) : s).precomposedStringWithCanonicalMapping }
        let file = clean((p as NSString).lastPathComponent), name = clean(FileManager.default.displayName(atPath: p))
        var cat = (i["LSApplicationCategoryType"] as? String ?? "").replacingOccurrences(of: "public.app-category.", with: "")
        let steam = !b.contains(".") && p.hasPrefix(NSHomeDirectory() + "/Applications")
        if cat.hasSuffix("-games") || steam { cat = "games" }
        var a = App(path: p, name: name, file: file, key: b + "|" + name, bundle: b, category: categories[cat].map { L($0[0], $0[1], $0[2]) } ?? "", tags: categories[cat]?.joined(separator: " ") ?? "", steam: steam)
        a.words = Find.words(name + " " + file)
        a.sounds = a.words.map(Find.sound)
        return a
    }
}

/// Поиск, который прощает: русскими буквами, в другой раскладке, с опечаткой, по названию папки или теме
enum Find {
    static func fold(_ s: String) -> String { s.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "ё", with: "е") }
    static func words(_ s: String) -> [String] { fold(s).split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    static let en = Array("qwertyuiop[]asdfghjkl;'zxcvbnm,."), ru = Array("йцукенгшщзхъфывапролджэячсмитьбю")
    static let swap: [Character: Character] = Dictionary(zip(en + ru, ru + en)) { a, _ in a }
    static let lat: [Character: String] = ["а":"a","б":"b","в":"v","г":"g","д":"d","е":"e","ж":"zh","з":"z","и":"i","й":"i","к":"k","л":"l","м":"m","н":"n","о":"o","п":"p","р":"r","с":"s","т":"t","у":"u","ф":"f","х":"h","ц":"ts","ч":"ch","ш":"sh","щ":"sh","ъ":"","ы":"i","ь":"","э":"e","ю":"u","я":"ia","і":"i","ї":"i","є":"e","ґ":"g"]
    /// Как слово звучит: «хром» и Chrome, «стим» и Steam дают одно и то же
    static func sound(_ w: String) -> String {
        var s = w
        for (a, b) in [("ch", "h"), ("ck", "k"), ("ph", "f"), ("oo", "u"), ("ea", "i"), ("ee", "i"), ("th", "t"), ("w", "v"), ("x", "ks"), ("y", "i"), ("c", "k"), ("q", "k")] { s = s.replacingOccurrences(of: a, with: b) }
        s = s.map { lat[$0] ?? String($0) }.joined()
        var o = ""; for c in s where c != o.last { o.append(c) }
        return o.count > 3 && o.hasSuffix("e") ? String(o.dropLast()) : o
    }
    static func near(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b); var r = Array(0...y.count)
        for i in 0..<x.count {
            var prev = r[0]; r[0] = i + 1
            for j in 0..<y.count { let t = r[j + 1]; r[j + 1] = min(r[j + 1] + 1, r[j] + 1, prev + (x[i] == y[j] ? 0 : 1)); prev = t }
        }
        return r[y.count] <= 1
    }
    static func score(_ a: App, _ q: String, folder: String) -> Int {
        let q = fold(q).trimmingCharacters(in: .whitespaces); if q.isEmpty { return 0 }
        var best = 0
        for (v, cost) in [(q, 0), (String(q.map { swap[$0] ?? $0 }), 25)] {
            for n in [fold(a.name), fold(a.file)] {
                if n == v { best = max(best, 120 - cost) } else if n.hasPrefix(v) { best = max(best, 100 - cost) } else if n.contains(" " + v) { best = max(best, 90 - cost) } else if v.count > 1, n.contains(v) { best = max(best, 70 - cost) }
            }
            if a.words.contains(where: { $0.hasPrefix(v) }) { best = max(best, 85 - cost) }
        }
        let s = words(q).map(sound).joined()
        if s.count > 1, a.sounds.contains(where: { $0.hasPrefix(s) }) || a.sounds.joined().hasPrefix(s) { best = max(best, 65) }
        if q.count > 2, words(folder + " " + a.tags).contains(where: { $0.hasPrefix(q) }) { best = max(best, 40) }
        if best == 0, s.count > 3, a.sounds.contains(where: { w in (s.count - 1...s.count + 1).contains { near(String(w.prefix($0)), s) } }) { best = 20 }
        return best
    }
}

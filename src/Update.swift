import AppKit
import CryptoKit

/// Новые версии с GitHub. Обращение к сети только здесь: при запуске, потом раз в сутки, и только если включено сообщать или обновлять
enum Update {
    struct Release: Equatable { let version: String, dmg: URL, sig: URL }
    struct Fail: LocalizedError { let errorDescription: String?; init(_ t: String) { errorDescription = t } }
    static let page = URL(string: "https://github.com/kosus-lab/polka/releases/latest")!
    /// Личные сборки под другим именем не обновляются: иначе они заменились бы на Polka
    static let mine = Bundle.main.bundleIdentifier == "io.github.kosuss.polka"
    private static let feed = ProcessInfo.processInfo.environment["LAUNCHPAD_FEED"].flatMap(URL.init) ?? URL(string: "https://api.github.com/repos/kosus-lab/polka/releases/latest")!   // LAUNCHPAD_FEED - для проверок, подпись нужна всё равно
    private static let key = try! Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: "p9M67fA0knVeU+XsB0QbHXyOqlwdeMeV5yj3FFq0EGo=")!)

    static var tell: Bool { get { prefs.object(forKey: "tell") as? Bool ?? true } set { prefs.set(newValue, forKey: "tell") } }
    static var auto: Bool { get { prefs.bool(forKey: "auto") } set { prefs.set(newValue, forKey: "auto") } }
    private static var next = Date.distantPast
    static var due: Bool { mine && (tell || auto) && Date() > next }
    static func newer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    private static func get(_ u: URL) throws -> Data {
        var out: Result<Data, Error> = .failure(Fail("GitHub")); let s = DispatchSemaphore(value: 0)
        let n = URLSession(configuration: .ephemeral); defer { n.finishTasksAndInvalidate() }
        n.dataTask(with: URLRequest(url: u, timeoutInterval: 30)) { d, r, e in
            if let e { out = .failure(e) } else if let h = r as? HTTPURLResponse, h.statusCode != 200 { out = .failure(Fail("GitHub: \(h.statusCode)")) } else if let d { out = .success(d) }
            s.signal()
        }.resume()
        s.wait(); return try out.get()
    }
    /// nil - новее ничего нет. Ответ приходит в главном потоке
    static func check(_ done: @escaping (Result<Release?, Error>) -> Void) {
        next = Date().addingTimeInterval(86400)
        DispatchQueue.global(qos: .utility).async {
            let r = Result<Release?, Error> {
                guard let j = try JSONSerialization.jsonObject(with: get(feed)) as? [String: Any], let tag = j["tag_name"] as? String else { throw Fail("GitHub") }
                let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                guard newer(v, than: appVersion) else { return nil }
                let files = Dictionary((j["assets"] as? [[String: Any]] ?? []).compactMap { a in (a["name"] as? String).flatMap { n in (a["browser_download_url"] as? String).flatMap(URL.init).map { (n, $0) } } }) { a, _ in a }
                guard let d = files["Polka-\(v).dmg"], let s = files["Polka-\(v).dmg.sig"] else { return nil }   // файлы ещё выкладываются
                return Release(version: v, dmg: d, sig: s)
            }
            DispatchQueue.main.async { if case .failure = r { next = Date().addingTimeInterval(3600) }; done(r) }   // нет связи - ещё раз через час
        }
    }
    @discardableResult private static func tool(_ p: String, _ a: [String]) -> Int32 {
        let t = Process(); t.executableURL = URL(fileURLWithPath: p); t.arguments = a; t.standardOutput = FileHandle.nullDevice; t.standardError = FileHandle.nullDevice
        do { try t.run() } catch { return -1 }; t.waitUntilExit(); return t.terminationStatus
    }
    /// Скачать, проверить подпись и поставить на место работающей программы. Настройки и раскладка лежат отдельно, их не касается
    static func install(_ r: Release, _ done: @escaping (Error?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var bad: Error?
            do { try put(r) } catch { bad = error }
            DispatchQueue.main.async { done(bad) }
        }
    }
    private static func put(_ r: Release) throws {
        let fm = FileManager.default, me = Bundle.main.bundleURL
        guard mine, !me.path.hasPrefix("/Volumes/"), !me.path.contains("/AppTranslocation/"), fm.isWritableFile(atPath: me.deletingLastPathComponent().path) else { throw Fail(L("Нет прав изменить программу в этой папке.", "Немає прав змінити програму в цій папці.", "No permission to change the app in this folder.")) }
        let data = try get(r.dmg), sig = try get(r.sig)
        guard let s = Data(base64Encoded: String(decoding: sig, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)), key.isValidSignature(s, for: data) else { throw Fail(L("Подпись обновления не сошлась, файл не установлен.", "Підпис оновлення не збігся, файл не встановлено.", "The update signature doesn’t match, nothing was installed.")) }
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString), disk = tmp.appendingPathComponent("disk"), file = tmp.appendingPathComponent("a.dmg")
        try fm.createDirectory(at: disk, withIntermediateDirectories: true); defer { try? fm.removeItem(at: tmp) }
        try data.write(to: file)
        let broken = Fail(L("Файл обновления повреждён.", "Файл оновлення пошкоджено.", "The update file is damaged."))
        guard tool("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", disk.path, file.path]) == 0 else { throw broken }
        defer { tool("/usr/bin/hdiutil", ["detach", "-quiet", "-force", disk.path]) }
        let app = disk.appendingPathComponent("Polka.app"), i = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        // версия внутри должна совпасть с обещанной: старый подписанный файл под видом нового не пройдёт
        guard i?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier, let v = i?["CFBundleShortVersionString"] as? String, v == r.version, newer(v, than: appVersion) else { throw broken }
        let near = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: me, create: true); defer { try? fm.removeItem(at: near) }
        let new = near.appendingPathComponent("Polka.app"); try fm.copyItem(at: app, to: new)
        guard tool("/usr/bin/codesign", ["--verify", "--strict", new.path]) == 0 else { throw broken }
        _ = try fm.replaceItemAt(me, withItemAt: new)
    }
    /// Закрыться и открыть новую версию. quiet - без показа сетки
    static func restart(quiet: Bool) {
        let t = Process(); t.executableURL = URL(fileURLWithPath: "/bin/sh")
        let env = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("LAUNCHPAD_") }.flatMap { ["--env", "\($0.key)=\($0.value)"] }
        t.arguments = ["-c", "p=$1; shift; while kill -0 $p 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open \"$@\"", "sh", "\(getpid())"] + (quiet ? ["-g"] : []) + env + [Bundle.main.bundlePath] + (quiet ? ["--args", "--quiet"] : [])
        try? t.run(); NSApp.terminate(nil)
    }
}

extension Delegate {
    /// При запуске, потом раз в сутки: по таймеру или при открытии сетки
    func watchUpdates() {
        guard Update.mine else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.lookForUpdate() }; t.tolerance = 1800
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.lookForUpdate() }
    }
    func lookForUpdate() {
        guard Update.due else { return }
        Update.check { r in if case .success(let f?) = r { self.fresh = f; self.board.notice = Update.tell ? self.noticeText : nil; self.quietUpdate() } }
    }
    var noticeText: String? { fresh.map { L("Вышла \(appName) \($0.version)", "Вийшла \(appName) \($0.version)", "\(appName) \($0.version) is out") } }
    /// Сама обновляется, только когда сетка закрыта и нет открытых окон
    func quietUpdate() {
        guard Update.auto, let f = fresh, !updating else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            guard Update.auto, !self.updating, !self.m.shown, NSApp.modalWindow == nil else { return }
            self.updating = true
            Update.install(f) { e in
                self.updating = false
                if e != nil { self.fresh = nil; self.board.notice = Update.tell ? L("Вышла \(appName) \(f.version)", "Вийшла \(appName) \(f.version)", "\(appName) \(f.version) is out") : nil; self.failed = f; return }   // не вышло само - остаётся плашка
                Update.restart(quiet: !self.m.shown)
            }
        }
    }
    func checkNow() {
        aside {
            Update.check { r in
                switch r {
                case .success(let f?): self.fresh = f; self.board.notice = self.noticeText; self.offer()
                case .success: _ = self.ask(L("У тебя последняя версия", "У тебе остання версія", "You’re up to date"), "\(appName) \(appVersion)", ["OK"])
                case .failure(let e): if !self.ask(L("Не получилось проверить обновления", "Не вдалося перевірити оновлення", "Couldn’t check for updates"), e.localizedDescription, ["OK", L("Открыть страницу", "Відкрити сторінку", "Open Page")]) { NSWorkspace.shared.open(Update.page) }
                }
            }
        }
    }
    func offer() {
        guard let f = fresh ?? failed, !updating else { return }
        let a = NSAlert(); a.messageText = L("Вышла \(appName) \(f.version)", "Вийшла \(appName) \(f.version)", "\(appName) \(f.version) is out")
        a.informativeText = L("Сейчас стоит \(appVersion). Раскладка и настройки останутся прежними.", "Зараз стоїть \(appVersion). Розкладка й налаштування залишаться такими самими.", "You have \(appVersion). Your layout and settings will stay the same.")
        for t in [L("Обновить", "Оновити", "Update"), L("Позже", "Пізніше", "Later"), L("Что нового", "Що нового", "What’s New")] { a.addButton(withTitle: t) }
        a.showsSuppressionButton = true; a.suppressionButton?.title = L("Дальше обновлять автоматически", "Надалі оновлювати автоматично", "Update automatically from now on"); a.suppressionButton?.state = Update.auto ? .on : .off
        NSApp.activate(ignoringOtherApps: true); let r = a.runModal()
        if r == .alertThirdButtonReturn { NSWorkspace.shared.open(Update.page); return }
        if r != .alertFirstButtonReturn { return }
        Update.auto = a.suppressionButton?.state == .on
        updating = true
        Update.install(f) { e in
            self.updating = false
            guard let e else { Update.restart(quiet: false); return }
            if self.ask(L("Не получилось обновить", "Не вдалося оновити", "Couldn’t update"), e.localizedDescription, [L("Скачать вручную", "Завантажити вручну", "Download Manually"), L("Отмена", "Скасувати", "Cancel")]) { NSWorkspace.shared.open(Update.page) }
        }
    }
}

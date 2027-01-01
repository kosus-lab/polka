import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class Panel: NSWindow { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { true } }

final class Delegate: NSObject, NSApplicationDelegate {
    let m = Model(); var w: Panel!, board: Board!; var hidAt = Date.distantPast
    var sum: CGFloat = 0, speed: CGFloat = 0, swiping = false, wheelAt = Date.distantPast
    let corner = Corner(); var hot: [EventHotKeyRef] = []
    var fresh: Update.Release?, failed: Update.Release?, updating = false

    func applicationDidFinishLaunching(_ n: Notification) {
        w = Panel(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = true; w.backgroundColor = .black; w.hasShadow = false; w.isReleasedWhenClosed = false; w.title = appName
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)   // под Dock, над окнами
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]; w.animationBehavior = .none
        board = Board(m); w.contentView = board; m.board = board; board.onNotice = { [weak self] in self?.aside { self?.offer() } }
        m.close = { [weak self] in self?.hide() }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .rightMouseDown]) { [weak self] e in self?.handle(e) ?? e }
        if installing() { return }
        let quiet = Login.launched
        welcome(); hotkey(); corner.start { [weak self] in if let s = self, !s.m.shown { s.toggle() } }
        Login.keep(); watchUpdates(); board.news = News.unread(first: m.restored != nil)
        if !quiet, !CommandLine.arguments.contains("--quiet") { show() }   // --quiet - после автообновления
        if CommandLine.arguments.contains("--bench") { bench() }
    }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows f: Bool) -> Bool { toggle(); return false }
    // Щелчок по значку в Dock сначала уводит фокус, потом шлёт «открыть»: не открываем заново
    func applicationDidResignActive(_ n: Notification) { if ProcessInfo.processInfo.environment["LAUNCHPAD_STAY"] == nil { hide() } }   // LAUNCHPAD_STAY=1 - для проверок
    func toggle() { if m.shown { hide() } else if Date().timeIntervalSince(hidAt) > 0.35 { show() } }

    func show() {
        let at = NSEvent.mouseLocation
        guard let s = NSScreen.screens.first(where: { $0.frame.contains(at) }) ?? NSScreen.main else { return }
        m.grid = Grid(size: s.frame.size, dock: max(24, s.visibleFrame.minY - s.frame.minY))
        m.query = ""; m.open = nil; m.pick = nil
        w.setFrame(s.frame, display: false); board.prepare(s)
        w.alphaValue = calm ? 1 : 0; NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
        m.shown = true; fade(1); board.focusSearch(); m.rescan(); lookForUpdate()
    }
    func hide() {
        if !m.shown || m.drag != nil { return }
        hidAt = Date(); m.shown = false; fade(0); quietUpdate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { if !self.m.shown { self.w.orderOut(nil); if NSApp.isActive { NSApp.hide(nil) } } }
    }

    func fade(_ a: CGFloat) { if calm { w.alphaValue = a } else { NSAnimationContext.runAnimationGroup { $0.duration = 0.15; w.animator().alphaValue = a } } }

    func handle(_ e: NSEvent) -> NSEvent? {
        guard m.shown, e.window == w else { return e }
        switch e.type {
        case .scrollWheel: wheel(e); return nil
        case .rightMouseDown: menu(e); return nil
        default: break
        }
        let cmd = e.modifierFlags.contains(.command)
        let naming = board.naming
        switch Int(e.keyCode) {
        case kVK_Escape: m.escape(); return nil
        case kVK_Return, kVK_ANSI_KeypadEnter: if naming { board.focusSearch(); return nil }; m.enter(); return nil
        case kVK_LeftArrow: if naming { return e }; cmd ? m.go(m.page - 1) : m.arrow(-1, 0); return nil
        case kVK_RightArrow: if naming { return e }; cmd ? m.go(m.page + 1) : m.arrow(1, 0); return nil
        case kVK_UpArrow: m.arrow(0, -1); return nil
        case kVK_DownArrow: m.arrow(0, 1); return nil
        default: return e
        }
    }
    func wheel(_ e: NSEvent) {
        guard m.query.isEmpty, m.open == nil, m.drag == nil else { return }
        let d = abs(e.scrollingDeltaX) >= abs(e.scrollingDeltaY) ? e.scrollingDeltaX : e.scrollingDeltaY
        if e.phase == [] && e.momentumPhase == [] {          // обычная мышь: щелчок колеса = страница
            if abs(d) > 0, Date().timeIntervalSince(wheelAt) > 0.3 { wheelAt = Date(); m.go(m.page + (d < 0 ? 1 : -1)) }
        } else if e.phase.contains(.began) { sum = d; speed = d; swiping = true; m.slide(sum) }
        else if e.phase.contains(.changed), swiping { sum += d; speed = speed * 0.5 + d * 0.5; m.slide(sum) }
        else if swiping, !e.phase.isDisjoint(with: [.ended, .cancelled]) { swiping = false; m.settle(sum, speed) }
    }
    func menu(_ e: NSEvent) {
        let p = CGPoint(x: e.locationInWindow.x, y: w.frame.height - e.locationInWindow.y)
        if board.covered(p) { return }
        items(p).popUp(positioning: nil, at: e.locationInWindow, in: w.contentView?.superview ?? w.contentView)
    }
    func items(_ p: CGPoint) -> NSMenu {
        let menu = NSMenu()
        func add(_ t: String, _ to: NSMenu? = nil, on: Bool = false, _ f: @escaping () -> Void) { let i = NSMenuItem(title: t, action: #selector(run(_:)), keyEquivalent: ""); i.target = self; i.representedObject = f; i.state = on ? .on : .off; (to ?? menu).addItem(i) }
        func sub(_ t: String) -> NSMenu { let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""), s = NSMenu(); i.submenu = s; menu.addItem(i); return s }
        guard let s = m.hit(p) else {   // пустое место
            let login = Login.on
            add(L("Запускать при входе в систему", "Запускати під час входу в систему", "Open at Login"), on: login) { self.setLogin(!login) }
            add(L("Клавиша: ", "Клавіша: ", "Shortcut: ") + Key.now.title + "…") { self.askKey() }
            let c = sub(L("Открывать углом экрана", "Відкривати кутом екрана", "Hot Corner"))
            for (i, n) in Corner.names.enumerated() { add(n, c, on: Corner.now == i) { Corner.now = i; self.corner.start { [weak self] in if let s = self, !s.m.shown { s.toggle() } } } }
            add(L("Закрывать щелчком по пустому месту", "Закривати клацанням по порожньому місцю", "Close by Clicking an Empty Spot"), on: Model.blank) { Model.blank.toggle() }
            let gone = m.hiddenApps
            if !gone.isEmpty {
                let h = sub(L("Вернуть скрытые", "Повернути приховані", "Show Hidden Apps"))
                for a in gone { add(a.name, h) { self.m.hide(a.path, false) } }
            }
            menu.addItem(.separator())
            if !Old.pages().isEmpty { add(L("Вернуть раскладку старого Launchpad…", "Повернути розкладку старого Launchpad…", "Restore Old Launchpad Layout…")) { self.askRestore() } }
            if Update.mine {
                let u = sub(L("Обновления", "Оновлення", "Updates"))
                add(L("Проверить сейчас (версия \(appVersion))…", "Перевірити зараз (версія \(appVersion))…", "Check Now (version \(appVersion))…"), u) { self.checkNow() }
                add(L("Сообщать о новых версиях", "Повідомляти про нові версії", "Notify About New Versions"), u, on: Update.tell) { Update.tell.toggle(); self.board.notice = Update.tell ? self.noticeText : nil; self.lookForUpdate() }
                add(L("Обновлять автоматически", "Оновлювати автоматично", "Update Automatically"), u, on: Update.auto) { Update.auto.toggle(); self.lookForUpdate() }
                add(L("Что изменилось", "Що змінилося", "What’s New"), u) { self.board.news = News.latest }
            }
            add(L("Завершить ", "Завершити ", "Quit ") + appName) { NSApp.terminate(nil) }
            return menu
        }
        add(L("Открыть", "Відкрити", "Open")) { self.m.press(s) }
        if s.folder != nil { add(L("Разобрать папку", "Розібрати папку", "Ungroup")) { self.m.dissolve(s.id) } }
        else {
            add(L("Показать в Finder", "Показати у Finder", "Show in Finder")) { self.hide(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: s.id)]) }
            if m.open != nil { add(L("Убрать из папки", "Прибрати з папки", "Remove from Folder")) { self.m.takeOut(s.id) } }
            menu.addItem(.separator())
            if m.isHidden(s.id) { add(L("Вернуть в сетку", "Повернути в сітку", "Show in Grid")) { self.m.hide(s.id, false) } }
            else { add(L("Скрыть из сетки", "Приховати із сітки", "Hide from Grid")) { self.m.hide(s.id, true) } }
            if !s.id.hasPrefix("/System/") { add(L("Удалить в Корзину…", "Перемістити в Смітник…", "Move to Trash…")) { self.askTrash(s.id) } }
        }
        return menu
    }
    @objc func run(_ i: NSMenuItem) { (i.representedObject as? () -> Void)?() }

    // Замер плавности: LAUNCHPAD_DIR=<временная> LAUNCHPAD_STAY=1 Launchpad --bench
    var link: CADisplayLink?, ticks: [Double] = [], cpu0 = 0.0
    func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
    func bench() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { print("BEGIN"); fflush(stdout); self.cpu0 = self.cpu(); self.link = self.w.displayLink(target: self, selector: #selector(self.tick)); self.link?.add(to: .main, forMode: .common) }
    }
    @objc func tick(_ l: CADisplayLink) {
        ticks.append(CACurrentMediaTime()); let t = ticks.last! - ticks[0]
        m.slide(-(1 - cos(t * 4)) / 2 * m.grid.size.width)
        if t < 5 { return }
        l.invalidate(); let g = zip(ticks.dropFirst(), ticks).map { $0 - $1 }.sorted()
        print(String(format: "END кадров/с %.0f, худший кадр %.1f мс, 99%% %.1f мс, процессор %.0f%%", Double(g.count) / t, g.last! * 1000, g[g.count * 99 / 100] * 1000, (cpu() - cpu0) / t * 100)); fflush(stdout); exit(0)
    }

    // MARK: установка и первый запуск
    func ask(_ t: String, _ d: String, _ b: [String], login: Bool = false) -> Bool {
        let a = NSAlert(); a.messageText = t; a.informativeText = d; b.forEach { a.addButton(withTitle: $0) }
        if login { a.showsSuppressionButton = true; a.suppressionButton?.title = L("Запускать при входе в систему, чтобы клавиша работала всегда", "Запускати під час входу в систему, щоб клавіша працювала завжди", "Open at login, so that the shortcut always works") }
        NSApp.activate(ignoringOtherApps: true); let r = a.runModal() == .alertFirstButtonReturn
        if login, a.suppressionButton?.state == .on { setLogin(true) }
        return r
    }
    /// Запустили прямо с диска или из «Загрузок»: предлагаем установить
    func installing() -> Bool {
        let me = Bundle.main.bundleURL, p = me.path
        guard p.hasPrefix("/Volumes/") || p.contains("/AppTranslocation/") || p.hasPrefix(NSHomeDirectory() + "/Downloads/") else { return false }
        guard ask(L("Установить \(appName)?", "Встановити \(appName)?", "Install \(appName)?"),
                  L("Программа скопируется в «Программы» и расставит иконки так, как они стояли в старом Launchpad.", "Програма скопіюється до «Програм» і розставить іконки так, як вони стояли у старому Launchpad.", "The app will be copied to Applications and will arrange your icons the way they were in the old Launchpad."),
                  [L("Установить", "Встановити", "Install"), L("Не сейчас", "Не зараз", "Not Now")]) else { NSApp.terminate(nil); return true }
        let to = URL(fileURLWithPath: "/Applications/\(me.deletingPathExtension().lastPathComponent).app"), fm = FileManager.default
        do {
            if fm.fileExists(atPath: to.path) {
                guard Bundle(url: to)?.bundleIdentifier == Bundle.main.bundleIdentifier else { throw CocoaError(.fileWriteFileExists) }
                for a in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "") where a != .current { a.terminate() }
                try fm.trashItem(at: to, resultingItemURL: nil)
            }
            try fm.copyItem(at: me, to: to)
            let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: to, configuration: c) { _, _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
        } catch {
            _ = ask(L("Не получилось установить", "Не вдалося встановити", "Couldn’t install"), L("Перетащи значок программы в папку «Программы» сам.", "Перетягни значок програми до папки «Програми» сам.", "Drag the app icon to the Applications folder instead.") + "\n\n" + error.localizedDescription, ["OK"]); NSApp.terminate(nil)
        }
        return true
    }
    /// Диалоги видны, только когда сетка спрятана
    func aside(_ f: @escaping () -> Void) { hide(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: f) }
    func setLogin(_ v: Bool) {
        do { try Login.set(v); if v, !Login.on { aside { SMAppService.openSystemSettingsLoginItems() } } }   // система просит подтвердить
        catch { aside { _ = self.ask(L("Не получилось изменить запуск при входе", "Не вдалося змінити запуск під час входу", "Couldn’t change Open at Login"), error.localizedDescription, ["OK"]) } }
    }
    func askKey() {
        aside {
            self.hot.forEach { UnregisterEventHotKey($0) }; self.hot = []
            let a = NSAlert(), f = KeyField(Key.now)
            a.messageText = L("Клавиша для \(appName)", "Клавіша для \(appName)", "Shortcut for \(appName)")
            a.informativeText = L("Нажми новое сочетание, например ⌥Пробел или ⌃⌥L. Подойдёт и одна клавиша из ряда F1-F12.", "Натисни нове сполучення, наприклад ⌥Пробіл або ⌃⌥L. Підійде й одна клавіша з ряду F1-F12.", "Press a new shortcut, for example ⌥Space or ⌃⌥L. A single key from the F1-F12 row works too.")
            a.accessoryView = f
            for t in [L("Сохранить", "Зберегти", "Save"), L("Отмена", "Скасувати", "Cancel"), L("Вернуть ", "Повернути ", "Use ") + Key.usual.title] { a.addButton(withTitle: t) }
            a.window.initialFirstResponder = f; NSApp.activate(ignoringOtherApps: true)
            let was = Key.now, r = a.runModal()
            if r == .alertFirstButtonReturn { Key.now = f.key } else if r == .alertThirdButtonReturn { Key.now = .usual }
            if !self.register() {
                Key.now = was; _ = self.register()
                _ = self.ask(L("Это сочетание занято", "Це сполучення зайняте", "This shortcut is taken"), L("Его использует другая программа. Осталось прежнее: ", "Його використовує інша програма. Залишилося попереднє: ", "Another app uses it. Keeping the previous one: ") + was.title, ["OK"])
            }
        }
    }
    func askTrash(_ path: String) {
        guard let app = m.apps[path] else { return }
        aside {
            if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleURL?.path == path }) {
                _ = self.ask(L("«\(app.name)» сейчас открыта", "«\(app.name)» зараз відкрита", "“\(app.name)” is open"), L("Закрой программу и попробуй ещё раз.", "Закрий програму і спробуй ще раз.", "Quit the app and try again."), ["OK"])
            } else if self.ask(L("Удалить «\(app.name)» в Корзину?", "Перемістити «\(app.name)» у Смітник?", "Move “\(app.name)” to the Trash?"), L("Настройки и документы программы останутся на Mac. Вернуть её можно из Корзины.", "Налаштування й документи програми залишаться на Mac. Повернути її можна зі Смітника.", "Its settings and documents stay on your Mac. You can put it back from the Trash."), [L("Удалить", "Перемістити", "Move to Trash"), L("Отмена", "Скасувати", "Cancel")]) {
                NSWorkspace.shared.recycle([URL(fileURLWithPath: path)]) { _, e in DispatchQueue.main.async {
                    if let e { _ = self.ask(L("Не получилось удалить «\(app.name)»", "Не вдалося видалити «\(app.name)»", "Couldn’t remove “\(app.name)”"), e.localizedDescription, ["OK"]) }
                    self.show()
                } }
                return
            }
            self.show()
        }
    }
    func welcome() {
        guard let r = m.restored, ProcessInfo.processInfo.environment["LAUNCHPAD_STAY"] == nil else { return }
        let net = Update.mine ? L("\n\nПри запуске и раз в день Polka спрашивает у GitHub, нет ли новой версии. Это можно выключить там же.", "\n\nПід час запуску й раз на день Polka питає у GitHub, чи немає нової версії. Це можна вимкнути там само.", "\n\nAt launch and once a day Polka asks GitHub if there is a new version. You can turn this off in the same menu.") : ""
        let how = L("\n\nЛистай двумя пальцами, начни печатать для поиска, перетащи иконку на иконку, чтобы сделать папку. Перетащи \(appName) из «Программ» в Dock, чтобы открывать одним щелчком. Ещё открывает \(Key.now.title). Остальное - по правой кнопке на пустом месте.\(net)", "\n\nГортай двома пальцями, почни друкувати для пошуку, перетягни іконку на іконку, щоб зробити папку. Перетягни \(appName) з «Програм» у Dock, щоб відкривати одним клацанням. Ще відкриває \(Key.now.title). Решта - правою кнопкою на порожньому місці.\(net)", "\n\nSwipe with two fingers, start typing to search, drop one icon on another to make a folder. Drag \(appName) from Applications to the Dock to open it with one click. \(Key.now.title) works too. Right-click an empty spot for more.\(net)")
        if r.apps > 0 { _ = ask(L("Всё на своих местах", "Усе на своїх місцях", "Everything is back in place"), L("Раскладка взята из старого Launchpad. Страниц: \(r.pages), папок: \(r.folders), программ: \(r.apps). Новые программы добавлены в конец.", "Розкладку взято зі старого Launchpad. Сторінок: \(r.pages), папок: \(r.folders), програм: \(r.apps). Нові програми додано в кінець.", "Layout restored from the old Launchpad. Pages: \(r.pages), folders: \(r.folders), apps: \(r.apps). New apps were added at the end.") + how, ["OK"], login: true) }
        else { _ = ask(L("Готово", "Готово", "All set"), L("Старой раскладки Launchpad на этом Mac не нашлось, поэтому программы стоят по алфавиту.", "Старої розкладки Launchpad на цьому Mac не знайшлося, тому програми стоять за абеткою.", "No old Launchpad layout was found on this Mac, so your apps are sorted by name.") + how, ["OK"], login: true) }
    }
    func askRestore() {
        aside {
            if self.ask(L("Вернуть раскладку старого Launchpad?", "Повернути розкладку старого Launchpad?", "Restore the old Launchpad layout?"), L("Нынешняя расстановка иконок и папок заменится старой.", "Поточне розташування іконок і папок заміниться старим.", "Your current icon and folder arrangement will be replaced."), [L("Вернуть", "Повернути", "Restore"), L("Отмена", "Скасувати", "Cancel")]) { self.m.restoreOld() }
            self.show()
        }
    }

    func hotkey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, d in Unmanaged<Delegate>.fromOpaque(d!).takeUnretainedValue().toggle(); return noErr }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        _ = register()
    }
    func register() -> Bool {
        let all = Key.now == .usual ? [Key.usual, .spare] : [Key.now]
        for (i, k) in all.enumerated() {
            var r: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(k.code), k.carbon, EventHotKeyID(signature: 0x4C504144, id: UInt32(i + 1)), GetApplicationEventTarget(), 0, &r) == noErr, let r { hot.append(r) }
        }
        return !hot.isEmpty
    }
}

// Проверка поиска из терминала: Launchpad --find хром
if let i = CommandLine.arguments.firstIndex(of: "--find") {
    let m = Model()
    for q in CommandLine.arguments[(i + 1)...] { m.query = q; print(q, "->", m.found.prefix(6).map(\.name).joined(separator: ", ")) }
    for (n, p) in m.pages.enumerated() { print("стр", n + 1, p.count, p.map { $0.folder.map { f in "[\(f)]" } ?? m.apps[$0.id]?.name ?? "?" }.joined(separator: ", ")) }
    for s in m.pages.joined() where s.folder != nil { print("[\(s.folder!)]", s.items.compactMap { m.apps[$0]?.name }.joined(separator: ", ")) }
    print("всего", m.apps.count, "на страницах", m.pages.joined().flatMap(\.items).count)
    exit(0)
}
// Проверка перетаскивания: LAUNCHPAD_DIR=<временная папка> Launchpad --drag
if CommandLine.arguments.contains("--drag"), ProcessInfo.processInfo.environment["LAUNCHPAD_DIR"] != nil {
    let m = Model(), g = m.grid
    let total = m.pages.joined().flatMap(\.items).sorted()
    func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    func ok(_ n: String, _ c: Bool) { print(c ? "ok  " : "BAD ", n) }
    func carry(_ a: CGPoint, _ stops: [(CGPoint, Double)]) { m.dragChanged(a, a); for (p, t) in stops { m.dragChanged(p, a); wait(t) }; m.dragEnded(stops.last!.0, a) }
    let side = { (i: Int) in CGPoint(x: g.center(i).x - g.cell.width * 0.45, y: g.center(i).y) }
    let a = m.pages[0][16].id, before = m.pages[0].count
    carry(g.center(16), [(side(12), 0.3)]); ok("сдвиг на другое место", m.pages[0][12].id == a && m.pages[0].count == before)
    let x = m.pages[0][14], y = m.pages[0][15]
    carry(g.center(14), [(g.center(15), 0.6)]); ok("новая папка из двух", m.pages[0].contains { $0.folder != nil && $0.items == [y.items[0], x.items[0]] })
    let f = m.pages[0].first { $0.items == [y.items[0], x.items[0]] }!; m.open = f.id
    ok("щелчок попадает в папке", m.hit(g.inner(1, 2))?.id == x.id)
    carry(g.inner(1, 2), [(CGPoint(x: g.side, y: g.top + 10), 0.6)]); ok("вынос из папки, папка из одной исчезла", m.open == nil && m.find(x.id) != nil && m.find(f.id) == nil)
    let z = m.pages[0].firstIndex { $0.folder == nil }!, zid = m.pages[0][z].id
    carry(g.center(z), [(CGPoint(x: g.size.width - 5, y: 400), 0.8), (side(0), 0.3)]); ok("на соседнюю страницу", m.page == 1 && m.pages[1][0].id == zid)
    m.page = 0; let b = m.pages[0].firstIndex { $0.folder != nil }!, c = m.pages[0].firstIndex { $0.folder == nil }!, cid = m.pages[0][c].id, fid = m.pages[0][b].id
    carry(g.center(c), [(g.center(b), 0.6)]); ok("в готовую папку", m.find(fid).map { m.pages[$0.0][$0.1].items.contains(cid) } ?? false)
    ok("ничего не потерялось", m.pages.joined().flatMap(\.items).sorted() == total)
    let n = Model(); ok("сохранилось на диск", n.pages == m.pages)
    exit(0)
}
// Проверка скрытия, клавиш и углов: LAUNCHPAD_DIR=<временная папка> Launchpad --extras
if CommandLine.arguments.contains("--extras"), ProcessInfo.processInfo.environment["LAUNCHPAD_DIR"] != nil {
    func ok(_ n: String, _ c: Bool) { print(c ? "ok  " : "BAD ", n) }
    let m = Model(), all = { (m: Model) in m.pages.joined().flatMap(\.items) }, total = all(m).count
    let x = m.pages.joined().first { $0.folder == nil }!.id
    m.hide(x, true); ok("скрытой нет в сетке", !all(m).contains(x) && all(m).count == total - 1)
    m.query = m.apps[x]!.name; ok("поиск находит скрытую", m.found.contains { $0.path == x }); m.query = ""
    let n = Model(); ok("скрытие сохранилось", n.isHidden(x) && !all(n).contains(x) && n.hiddenApps.map(\.path) == [x])
    n.hide(x, false); ok("вернулась", all(n).contains(x) && all(n).count == total && n.hiddenApps.isEmpty)
    if let f = n.pages.joined().first(where: { $0.folder != nil && $0.items.count > 1 }) {
        let y = f.items[0]; n.open = f.id; n.hide(y, true); ok("скрыта из папки, папка открыта", n.folder.map { !$0.items.contains(y) } ?? false)
        n.hide(y, false); ok("вернулась в свою папку", n.folder?.items.contains(y) ?? false)
        for i in f.items { n.hide(i, true) }; ok("пустая папка закрылась", n.open == nil && n.find(f.id) == nil)
        for i in f.items { n.hide(i, false) }; ok("ничего не потерялось", Set(all(n)).count == total && all(n).count == total)
    }
    ok("клавиши: буква без добавок нельзя", Key.from(code: kVK_ANSI_A, flags: [], letter: "a") == nil && Key.from(code: kVK_ANSI_C, flags: .command, letter: "c") == nil)
    let k = Key.from(code: kVK_Space, flags: [.option, .shift], letter: " ")!; Key.now = k; ok("клавиши: \(k.title) сохранилась", Key.now == k && k.carbon == UInt32(optionKey | shiftKey)); Key.now = .usual; ok("клавиши: снова \(Key.usual.title)", Key.now == .usual && Key.now.carbon == UInt32(optionKey))
    ok("обновления: версии сравниваются числами", Update.newer("1.1.1", than: "1.1") && Update.newer("1.10", than: "1.9") && !Update.newer("1.1", than: "1.1.1") && !Update.newer("1.1.1", than: "1.1.1"))
    ok("обновления: сообщать - да, ставить самой - нет", Update.tell && !Update.auto)
    var shut = 0; n.close = { shut += 1 }; n.open = nil
    func tap(_ p: CGPoint) { n.dragChanged(p, p); n.dragEnded(p, p) }
    let void = CGPoint(x: 3, y: 3)
    prefs.removeObject(forKey: "blank"); tap(void); ok("пустое место: сначала закрывает", Model.blank && n.hit(void) == nil && shut == 1)
    Model.blank = false; tap(void); ok("пустое место: выключено - не закрывает", shut == 1)
    if let f = n.pages.joined().first(where: { $0.folder != nil }) { n.open = f.id; tap(void); ok("пустое место: открытая папка всё равно закрывается", n.open == nil && shut == 1) }
    n.escape(); ok("пустое место: Esc закрывает всегда", shut == 2); prefs.removeObject(forKey: "blank")
    News.seen = nil; ok("что изменилось: есть запись об этой версии, после обновления показать", News.all[0].version == appVersion && !News.latest.isEmpty && News.unread(first: false) == News.latest)
    ok("что изменилось: при первой установке молчит", News.unread(first: true).isEmpty && News.unread(first: false).isEmpty)
    News.seen = "1.1.1"; ok("что изменилось: после 1.1.1 показать", !News.unread(first: false).isEmpty); News.seen = nil
    let r = CGRect(x: 0, y: 0, width: 1000, height: 800), spots = [CGPoint(x: 0, y: 800), CGPoint(x: 999.5, y: 800), CGPoint(x: 0, y: 0.5), CGPoint(x: 999.5, y: 0.5)]
    ok("углы не путаются", (1...4).allSatisfy { c in spots.enumerated().allSatisfy { Corner.inside($1, r, c) == ($0 + 1 == c) } } && !Corner.inside(spots[0], r, 0))
    exit(0)
}
// Автозапуск из терминала: Polka --login on | off (без слова - только состояние)
if let i = CommandLine.arguments.firstIndex(of: "--login") {
    if CommandLine.arguments.count > i + 1 { do { try Login.set(CommandLine.arguments[i + 1] == "on") } catch { print("ошибка:", error.localizedDescription) } }
    print("автозапуск:", Login.on ? "включён" : "выключен", SMAppService.mainApp.status.rawValue); exit(0)
}
let app = NSApplication.shared, delegate = Delegate()
app.delegate = delegate; app.setActivationPolicy(.accessory)   // как системный Launchpad: нет в Cmd+Tab и нет точки в Dock
let bar = NSMenu(), first = NSMenuItem(), sub = NSMenu(), second = NSMenuItem(), edit = NSMenu(title: L("Правка", "Редагування", "Edit"))
sub.addItem(withTitle: L("Завершить ", "Завершити ", "Quit ") + appName, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
for (t, a, k) in [(L("Вырезать", "Вирізати", "Cut"), #selector(NSText.cut(_:)), "x"), (L("Скопировать", "Скопіювати", "Copy"), #selector(NSText.copy(_:)), "c"), (L("Вставить", "Вставити", "Paste"), #selector(NSText.paste(_:)), "v"), (L("Выбрать всё", "Вибрати все", "Select All"), #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: t, action: a, keyEquivalent: k) }
first.submenu = sub; second.submenu = edit; bar.addItem(first); bar.addItem(second); app.mainMenu = bar
app.run()

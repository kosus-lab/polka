import AppKit
import Carbon.HIToolbox

final class Panel: NSWindow { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { true } }

final class Delegate: NSObject, NSApplicationDelegate {
    let m = Model(); var w: Panel!, board: Board!; var hidAt = Date.distantPast
    var sum: CGFloat = 0, speed: CGFloat = 0, swiping = false, wheelAt = Date.distantPast

    func applicationDidFinishLaunching(_ n: Notification) {
        w = Panel(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = true; w.backgroundColor = .black; w.hasShadow = false; w.isReleasedWhenClosed = false; w.title = appName
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)   // под Dock, над окнами
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]; w.animationBehavior = .none
        board = Board(m); w.contentView = board; m.board = board
        m.close = { [weak self] in self?.hide() }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .rightMouseDown]) { [weak self] e in self?.handle(e) ?? e }
        if installing() { return }
        welcome(); hotkey(); show()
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
        m.shown = true; fade(1); board.focusSearch(); m.rescan()
    }
    func hide() {
        if !m.shown || m.drag != nil { return }
        hidAt = Date(); m.shown = false; fade(0)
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
        let menu = NSMenu()
        func add(_ t: String, _ f: @escaping () -> Void) { let i = NSMenuItem(title: t, action: #selector(run(_:)), keyEquivalent: ""); i.target = self; i.representedObject = f; menu.addItem(i) }
        guard let s = m.hit(p) else {   // пустое место
            if !Old.pages().isEmpty { add(L("Вернуть раскладку старого Launchpad…", "Повернути розкладку старого Launchpad…", "Restore Old Launchpad Layout…")) { self.askRestore() } }
            add(L("Завершить ", "Завершити ", "Quit ") + appName) { NSApp.terminate(nil) }
            menu.popUp(positioning: nil, at: e.locationInWindow, in: w.contentView?.superview ?? w.contentView); return
        }
        add(L("Открыть", "Відкрити", "Open")) { self.m.press(s) }
        if s.folder != nil { add(L("Разобрать папку", "Розібрати папку", "Ungroup")) { self.m.dissolve(s.id) } }
        else {
            add(L("Показать в Finder", "Показати у Finder", "Show in Finder")) { self.hide(); NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: s.id)]) }
            if m.open != nil { add(L("Убрать из папки", "Прибрати з папки", "Remove from Folder")) { self.m.takeOut(s.id) } }
        }
        menu.popUp(positioning: nil, at: e.locationInWindow, in: w.contentView?.superview ?? w.contentView)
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
    func ask(_ t: String, _ d: String, _ b: [String]) -> Bool {
        let a = NSAlert(); a.messageText = t; a.informativeText = d; b.forEach { a.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true); return a.runModal() == .alertFirstButtonReturn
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
    func welcome() {
        guard let r = m.restored, ProcessInfo.processInfo.environment["LAUNCHPAD_STAY"] == nil else { return }
        let how = L("\n\nЛистай двумя пальцами, начни печатать для поиска, перетащи иконку на иконку, чтобы сделать папку. Перетащи \(appName) из «Программ» в Dock, чтобы открывать одним щелчком. Ещё открывает F4.", "\n\nГортай двома пальцями, почни друкувати для пошуку, перетягни іконку на іконку, щоб зробити папку. Перетягни \(appName) з «Програм» у Dock, щоб відкривати одним клацанням. Ще відкриває F4.", "\n\nSwipe with two fingers, start typing to search, drop one icon on another to make a folder. Drag \(appName) from Applications to the Dock to open it with one click. F4 works too.")
        if r.apps > 0 { _ = ask(L("Всё на своих местах", "Усе на своїх місцях", "Everything is back in place"), L("Раскладка взята из старого Launchpad. Страниц: \(r.pages), папок: \(r.folders), программ: \(r.apps). Новые программы добавлены в конец.", "Розкладку взято зі старого Launchpad. Сторінок: \(r.pages), папок: \(r.folders), програм: \(r.apps). Нові програми додано в кінець.", "Layout restored from the old Launchpad. Pages: \(r.pages), folders: \(r.folders), apps: \(r.apps). New apps were added at the end.") + how, ["OK"]) }
        else { _ = ask(L("Готово", "Готово", "All set"), L("Старой раскладки Launchpad на этом Mac не нашлось, поэтому программы стоят по алфавиту.", "Старої розкладки Launchpad на цьому Mac не знайшлося, тому програми стоять за абеткою.", "No old Launchpad layout was found on this Mac, so your apps are sorted by name.") + how, ["OK"]) }
    }
    func askRestore() {
        hide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            if self.ask(L("Вернуть раскладку старого Launchpad?", "Повернути розкладку старого Launchpad?", "Restore the old Launchpad layout?"), L("Нынешняя расстановка иконок и папок заменится старой.", "Поточне розташування іконок і папок заміниться старим.", "Your current icon and folder arrangement will be replaced."), [L("Вернуть", "Повернути", "Restore"), L("Отмена", "Скасувати", "Cancel")]) { self.m.restoreOld() }
            self.show()
        }
    }

    func hotkey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), ref: EventHotKeyRef?
        InstallEventHandler(GetApplicationEventTarget(), { _, _, d in Unmanaged<Delegate>.fromOpaque(d!).takeUnretainedValue().toggle(); return noErr }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_F4), 0, EventHotKeyID(signature: 0x4C504144, id: 1), GetApplicationEventTarget(), 0, &ref)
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
let app = NSApplication.shared, delegate = Delegate()
app.delegate = delegate; app.setActivationPolicy(.accessory)   // как системный Launchpad: нет в Cmd+Tab и нет точки в Dock
let bar = NSMenu(), first = NSMenuItem(), sub = NSMenu(), second = NSMenuItem(), edit = NSMenu(title: L("Правка", "Редагування", "Edit"))
sub.addItem(withTitle: L("Завершить ", "Завершити ", "Quit ") + appName, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
for (t, a, k) in [(L("Вырезать", "Вирізати", "Cut"), #selector(NSText.cut(_:)), "x"), (L("Скопировать", "Скопіювати", "Copy"), #selector(NSText.copy(_:)), "c"), (L("Вставить", "Вставити", "Paste"), #selector(NSText.paste(_:)), "v"), (L("Выбрать всё", "Вибрати все", "Select All"), #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: t, action: a, keyEquivalent: k) }
first.submenu = sub; second.submenu = edit; bar.addItem(first); bar.addItem(second); app.mainMenu = bar
app.run()

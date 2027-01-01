import AppKit
import Carbon.HIToolbox
import ServiceManagement

/// Настройки. В проверках (LAUNCHPAD_DIR) - отдельные, чтобы не трогать настоящие
let prefs: UserDefaults = ProcessInfo.processInfo.environment["LAUNCHPAD_DIR"] == nil ? .standard : UserDefaults(suiteName: (Bundle.main.bundleIdentifier ?? "polka") + ".test")!

/// Запуск при входе в систему
enum Login {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ v: Bool) throws { prefs.set(v, forKey: "login"); if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
    /// После обновления система может забыть автозапуск: возвращаем, если человек его включал и сам не снимал в настройках Mac
    static func keep() {
        let was = prefs.string(forKey: "ran"); prefs.set(appVersion, forKey: "ran")
        if on { prefs.set(true, forKey: "login") } else if prefs.bool(forKey: "login") { if was != appVersion, SMAppService.mainApp.status != .requiresApproval { try? SMAppService.mainApp.register() } else { prefs.set(false, forKey: "login") } }
    }
    /// Запустила система, а не человек: сетку не показываем
    static var launched: Bool {
        if let e = NSAppleEventManager.shared().currentAppleEvent, e.eventID == AEEventID(kAEOpenApplication), e.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) { return true }
        guard on else { return false }
        setutxent(); defer { endutxent() }   // запасной признак: вход был меньше минуты назад
        while let u = getutxent() {
            let line = withUnsafeBytes(of: u.pointee.ut_line) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            if u.pointee.ut_type == USER_PROCESS, line == "console" { return Date().timeIntervalSince1970 - Double(u.pointee.ut_tv.tv_sec) < 60 }
        }
        return false
    }
}

/// Сочетание клавиш, которое открывает сетку
struct Key: Equatable {
    var code: Int, mods: UInt, name: String
    /// Пока своя клавиша не выбрана, работает эта и запасная F4
    static let usual = Key(code: kVK_Space, mods: NSEvent.ModifierFlags.option.rawValue, name: special[kVK_Space]!), spare = Key(code: kVK_F4, mods: 0, name: "F4")
    static let functional: [Int: String] = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"]
    static let special: [Int: String] = [kVK_Space: L("Пробел", "Пробіл", "Space"), kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]

    static var now: Key {
        get { guard let d = prefs.dictionary(forKey: "key"), let c = d["code"] as? Int, let m = d["mods"] as? Int, let n = d["name"] as? String else { return usual }; return Key(code: c, mods: UInt(m), name: n) }
        set { if newValue == usual { prefs.removeObject(forKey: "key") } else { prefs.set(["code": newValue.code, "mods": Int(newValue.mods), "name": newValue.name], forKey: "key") } }
    }
    /// nil - такое сочетание помешает печатать или другим программам: нужна F-клавиша, либо ⌃, ⌥ или ⌘ вместе с ⇧
    static func from(code: Int, flags: NSEvent.ModifierFlags, letter: String) -> Key? {
        let f = flags.intersection([.control, .option, .shift, .command])
        guard functional[code] != nil || f.contains(.control) || f.contains(.option) || f.isSuperset(of: [.command, .shift]) else { return nil }
        let n = functional[code] ?? special[code] ?? letter.uppercased()
        if n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return Key(code: code, mods: f.rawValue, name: n)
    }
    private var flags: NSEvent.ModifierFlags { .init(rawValue: mods) }
    var title: String { (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "") + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "") + name }
    var carbon: UInt32 { UInt32((flags.contains(.control) ? controlKey : 0) | (flags.contains(.option) ? optionKey : 0) | (flags.contains(.shift) ? shiftKey : 0) | (flags.contains(.command) ? cmdKey : 0)) }
}

/// Поле в окне выбора: показывает нажатое сочетание
final class KeyField: NSView {
    var key: Key { didSet { text.stringValue = key.title; text.textColor = .labelColor } }
    private let text = NSTextField(labelWithString: "")
    init(_ k: Key) {
        key = k; super.init(frame: NSRect(x: 0, y: 0, width: 230, height: 54))
        wantsLayer = true; layer!.cornerRadius = 10; layer!.borderWidth = 2; layer!.borderColor = NSColor.controlAccentColor.cgColor
        text.stringValue = k.title; text.font = .systemFont(ofSize: 26, weight: .semibold); text.alignment = .center; text.frame = NSRect(x: 0, y: 9, width: 230, height: 34); addSubview(text)
        setAccessibilityElement(true); setAccessibilityRole(.textField); setAccessibilityLabel(L("Сочетание клавиш", "Сполучення клавіш", "Shortcut"))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func accessibilityValue() -> Any? { key.title }
    private func take(_ e: NSEvent) -> Bool {
        guard let k = Key.from(code: Int(e.keyCode), flags: e.modifierFlags, letter: e.characters(byApplyingModifiers: []) ?? "") else { return false }
        key = k; return true
    }
    override func keyDown(with e: NSEvent) { if !take(e) { super.keyDown(with: e) } }
    override func performKeyEquivalent(with e: NSEvent) -> Bool { take(e) }
}

/// Открытие через угол экрана. Пока выключено, за мышью не следим
final class Corner {
    static let names = [L("Выключен", "Вимкнено", "Off"), L("Левый верхний", "Лівий верхній", "Top Left"), L("Правый верхний", "Правий верхній", "Top Right"), L("Левый нижний", "Лівий нижній", "Bottom Left"), L("Правый нижний", "Правий нижній", "Bottom Right")]
    static var now: Int { get { let n = prefs.integer(forKey: "corner"); return names.indices.contains(n) ? n : 0 } set { prefs.set(newValue, forKey: "corner") } }
    static func inside(_ p: CGPoint, _ r: CGRect, _ c: Int) -> Bool {
        guard c > 0 else { return false }
        return (c == 1 || c == 3 ? p.x <= r.minX + 2 : p.x >= r.maxX - 2) && (c < 3 ? p.y >= r.maxY - 2 : p.y <= r.minY + 2)
    }
    private var watch: Any?, armed = true
    /// Угол срабатывает один раз, пока курсор из него не уйдёт
    func start(_ open: @escaping () -> Void) {
        if let w = watch { NSEvent.removeMonitor(w); watch = nil }
        let c = Corner.now; if c == 0 { return }
        armed = true
        watch = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            guard let self else { return }
            let p = NSEvent.mouseLocation
            let hit = NSScreen.screens.contains { $0.frame.insetBy(dx: -1, dy: -1).contains(p) && Corner.inside(p, $0.frame, c) }
            if hit, self.armed { self.armed = false; open() } else if !hit { self.armed = true }
        }
    }
}

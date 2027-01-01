import AppKit

/// Картинки рисуются один раз, дальше их двигает видеокарта
enum Art {
    static let px = 256
    private static var icons: [String: CGImage] = [:], labels: [String: (CGImage, CGSize)] = [:]
    private static var busy = Set<String>()
    private static let queue = DispatchQueue(label: "icons", qos: .userInitiated)

    static func draw(_ w: Int, _ h: Int, _ f: () -> Void) -> CGImage? {
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); c.interpolationQuality = .high
        f(); return c.makeImage()
    }
    static func icon(_ p: String) -> CGImage? { icons[p] }
    static func load(_ paths: [String], _ done: @escaping () -> Void) {
        let need = paths.filter { icons[$0] == nil && busy.insert($0).inserted }
        if need.isEmpty { return }
        queue.async {
            var got: [String: CGImage] = [:]
            for p in need { autoreleasepool { let i = NSWorkspace.shared.icon(forFile: p); got[p] = draw(px, px) { i.draw(in: NSRect(x: 0, y: 0, width: px, height: px)) } } }
            DispatchQueue.main.async { icons.merge(got) { $1 }; busy.subtract(need); done() }
        }
    }
    static func folder(_ items: [String]) -> CGImage? {
        let s = CGFloat(px), a = s * 0.215, step = s * 0.245, o = s * 0.1475
        return draw(px, px) {
            for (i, p) in items.prefix(9).enumerated() { if let g = icons[p] { NSGraphicsContext.current?.cgContext.draw(g, in: CGRect(x: o + CGFloat(i % 3) * step, y: s - o - a - CGFloat(i / 3) * step, width: a, height: a)) } }
        }
    }
    static func label(_ t: String, _ font: CGFloat, _ width: CGFloat, _ scale: CGFloat) -> (CGImage, CGSize)? {
        let key = "\(t)|\(font)|\(width)|\(scale)"
        if let x = labels[key] { return x }
        let st = NSMutableParagraphStyle(); st.alignment = .center; st.lineBreakMode = .byTruncatingTail
        let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(0.55); sh.shadowBlurRadius = 3 * scale; sh.shadowOffset = NSSize(width: 0, height: -scale)
        let at = NSAttributedString(string: t, attributes: [.font: NSFont.systemFont(ofSize: font * scale, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: st, .shadow: sh])
        let w = min(width * scale, ceil(at.size().width) + 10 * scale), h = ceil(font * 1.5 * scale)
        guard let i = draw(Int(w), Int(h), { at.draw(with: NSRect(x: 0, y: h * 0.2, width: w, height: h), options: [.truncatesLastVisibleLine]) }) else { return nil }
        labels[key] = (i, CGSize(width: w / scale, height: h / scale)); return labels[key]
    }
    /// Заголовок и пункты с переносом строк
    static func note(_ title: String, _ items: [String], _ font: CGFloat, _ width: CGFloat, _ scale: CGFloat) -> (CGImage, CGSize)? {
        let t = NSMutableAttributedString(), f = font * scale
        func add(_ s: String, _ n: NSFont, _ white: CGFloat, _ gap: CGFloat, _ indent: CGFloat, _ tail: CGFloat) {
            let p = NSMutableParagraphStyle(); p.paragraphSpacingBefore = gap; p.headIndent = indent; p.tailIndent = -tail; p.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
            t.append(NSAttributedString(string: s, attributes: [.font: n, .foregroundColor: NSColor(white: 1, alpha: white), .paragraphStyle: p]))
        }
        add(title, .systemFont(ofSize: f * 1.1, weight: .semibold), 1, 0, 0, f * 2)   // справа место под крестик
        for i in items { add("\n•\t" + i, .systemFont(ofSize: f), 0.92, f * 0.55, f, 0) }
        let o: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading], w = width * scale, h = ceil(t.boundingRect(with: NSSize(width: w, height: 1e5), options: o).height)
        return draw(Int(w), Int(h)) { t.draw(with: NSRect(x: 0, y: 0, width: w, height: h), options: o) }.map { ($0, CGSize(width: width, height: h / scale)) }
    }
    static func reset() { labels = [:] }

    /// Обои, размытые один раз
    static func wallpaper(_ u: URL?) -> CGImage? {
        guard let u, let s = CGImageSourceCreateWithURL(u as CFURL, nil),
              let t = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 320] as CFDictionary) else { return nil }
        let i = CIImage(cgImage: t), b = i.clampedToExtent().applyingGaussianBlur(sigma: 12).applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.15]).cropped(to: i.extent)
        guard let g = CIContext().createCGImage(b, from: i.extent) else { return nil }
        return draw(t.width, t.height) { let r = CGRect(x: 0, y: 0, width: t.width, height: t.height); NSGraphicsContext.current?.cgContext.draw(g, in: r); NSColor.black.withAlphaComponent(0.38).setFill(); r.fill() }
    }
}

final class Tile: CALayer {
    let glow = CALayer(), plate = CALayer(), pic = CALayer(), text = CALayer()
    var key = ""
    override init() {
        super.init()
        for l in [glow, plate, pic, text] { addSublayer(l) }
        plate.backgroundColor = CGColor(gray: 1, alpha: 0.24); plate.cornerCurve = .continuous
        glow.backgroundColor = CGColor(gray: 1, alpha: 0.22); glow.cornerRadius = 20; glow.cornerCurve = .continuous; glow.isHidden = true
        pic.minificationFilter = .trilinear
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// Середина плитки - (0, 0)
    func set(_ s: Slot, _ m: Model, _ scale: CGFloat, label: Bool = true) {
        let g = m.grid, i = g.icon, title = m.title(s)
        let ready = s.folder == nil ? (Art.icon(s.items[0]) == nil ? 0 : 1) : s.items.prefix(9).filter { Art.icon($0) != nil }.count
        let k = "\(title)|\(s.folder == nil ? s.items[0] : s.items.prefix(9).joined(separator: "|"))|\(s.folder != nil)|\(ready)|\(i)|\(g.cell.width)|\(scale)|\(label)"
        if k == key { return }; key = k
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        let gap = i * 0.03, th = g.font * 1.5, top = -(i + gap + th) / 2, f = CGRect(x: -i / 2, y: top, width: i, height: i)
        glow.frame = CGRect(x: -min(g.cell.width - 4, i * 1.5) / 2, y: top - 6, width: min(g.cell.width - 4, i * 1.5), height: i + gap + th + 12)
        plate.bounds = CGRect(x: 0, y: 0, width: i * 0.84, height: i * 0.84); plate.position = CGPoint(x: 0, y: f.midY); plate.cornerRadius = i * 0.21
        plate.isHidden = s.folder == nil
        pic.bounds = CGRect(x: 0, y: 0, width: i, height: i); pic.position = CGPoint(x: 0, y: f.midY)
        pic.contents = s.folder == nil ? Art.icon(s.items[0]) : Art.folder(s.items)
        if label, let (img, z) = Art.label(title, g.font, g.cell.width - 8, scale) { text.contents = img; text.contentsScale = scale; text.frame = CGRect(x: -z.width / 2, y: top + i + gap, width: z.width, height: z.height) } else { text.contents = nil }
    }
}

/// Нажатие для VoiceOver
final class Spot: NSAccessibilityElement { var act: () -> Void = {}; override func accessibilityPerformPress() -> Bool { act(); return true } }

final class Stage: NSView { override var isFlipped: Bool { true }; override func hitTest(_ p: NSPoint) -> NSView? { nil } }

final class Board: NSView, NSTextFieldDelegate {
    let m: Model
    private let stage = Stage(), back = CALayer(), track = CALayer(), box = CALayer(), boxPlate = CALayer(), list = CALayer(), dots = CALayer(), bar = CALayer(), lens = CALayer(), cross = CALayer()
    private let search = NSTextField(), name = NSTextField(), none = NSTextField(labelWithString: L("Ничего не нашлось", "Нічого не знайшлося", "No Results"))
    private var tiles: [String: Tile] = [:], inBox: [String: Tile] = [:], inList: [String: Tile] = [:]
    private var carried: Tile?, openId: String?, wall: URL?, scale: CGFloat = 2, began: CGPoint?, grab: CGFloat = 0, sliding = false
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }

    init(_ m: Model) {
        self.m = m; super.init(frame: .zero)
        wantsLayer = true; stage.wantsLayer = true; stage.autoresizingMask = [.width, .height]; addSubview(stage)
        back.contentsGravity = .resizeAspectFill; back.backgroundColor = CGColor(gray: 0.16, alpha: 1); back.isOpaque = true
        for l in [track, box, list, dots] { l.anchorPoint = .zero; l.allowsGroupOpacity = false }
        for l in [back, track, box, list, dots, bar] { stage.layer!.addSublayer(l) }
        boxPlate.backgroundColor = CGColor(gray: 1, alpha: 0.18); boxPlate.cornerRadius = 34; boxPlate.cornerCurve = .continuous; box.addSublayer(boxPlate); box.isHidden = true
        bar.backgroundColor = CGColor(gray: 1, alpha: 0.16); bar.cornerRadius = 12; bar.cornerCurve = .continuous; bar.addSublayer(lens); bar.addSublayer(cross)
        pill.backgroundColor = CGColor(srgbRed: 0.36, green: 0.4, blue: 0.9, alpha: 1); pill.cornerRadius = 12; pill.cornerCurve = .continuous; pill.isHidden = true; pill.addSublayer(pillText); stage.layer!.addSublayer(pill)
        card.backgroundColor = CGColor(srgbRed: 0.15, green: 0.16, blue: 0.3, alpha: 1); card.cornerRadius = 18; card.cornerCurve = .continuous; card.isHidden = true; card.addSublayer(cardText); card.addSublayer(cardX); stage.layer!.addSublayer(card)
        for f in [search, name] { f.isBordered = false; f.drawsBackground = false; f.focusRingType = .none; f.textColor = .white; f.delegate = self; f.cell?.isScrollable = true; f.cell?.wraps = false; f.appearance = NSAppearance(named: .darkAqua); addSubview(f) }
        search.setAccessibilityLabel(L("Поиск", "Пошук", "Search")); name.alignment = .center; name.isHidden = true; name.setAccessibilityLabel(L("Название папки", "Назва папки", "Folder Name"))
        none.textColor = NSColor.white.withAlphaComponent(0.75); none.font = .systemFont(ofSize: 24, weight: .medium); none.alignment = .center; none.isHidden = true; addSubview(none)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Плашка о новой версии справа вверху
    var notice: String? { didSet { if notice != oldValue { sync() } } }
    var onNotice: () -> Void = {}
    private let pill = CALayer(), pillText = CALayer()
    private func showNotice() {
        pill.isHidden = notice == nil || m.drag != nil
        guard let n = notice, let (img, z) = Art.label(n, m.grid.font, 420, scale) else { return }
        let w = z.width + 34, h = m.grid.font + 26
        pill.frame = CGRect(x: m.grid.size.width - m.grid.side * 0.5 - w, y: bar.frame.midY - h / 2, width: w, height: h)
        pillText.contents = img; pillText.contentsScale = scale; pillText.frame = CGRect(x: (w - z.width) / 2, y: (h - z.height) / 2, width: z.width, height: z.height)
    }

    /// Что изменилось после обновления: под плашкой о новой версии. Закрывается щелчком
    var news: [String] = [] { didSet { if news != oldValue { cardKey = ""; sync() } } }
    private let card = CALayer(), cardText = CALayer(), cardX = CALayer()
    private var cardKey = ""
    private func showNews() {
        card.isHidden = news.isEmpty || m.drag != nil || m.open != nil || !m.query.isEmpty
        let f = m.grid.font, k = "\(f)|\(scale)|\(bar.frame)|\(m.grid.size)"
        if card.isHidden || k == cardKey { return }
        guard let (img, z) = Art.note(News.title, news, f, f * 23, scale) else { return }
        cardKey = k
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        let pad = f * 1.1, w = z.width + pad * 2, x = cross.bounds.size
        card.frame = CGRect(x: m.grid.size.width - m.grid.side * 0.5 - w, y: bar.frame.maxY + 12, width: w, height: z.height + pad * 2)
        cardText.contents = img; cardText.contentsScale = scale; cardText.frame = CGRect(x: pad, y: pad, width: z.width, height: z.height)
        cardX.contents = cross.contents; cardX.opacity = 0.8; cardX.frame = CGRect(x: w - pad * 0.8 - x.width, y: pad * 0.9, width: x.width, height: x.height)
    }
    private func readNews() { News.seen = appVersion; news = []; focusSearch() }
    /// Точка закрыта плашкой: иконка под ней не нажимается
    func covered(_ p: CGPoint) -> Bool { (!pill.isHidden && pill.frame.contains(p)) || (!card.isHidden && card.frame.contains(p)) }

    // MARK: подготовка
    func prepare(_ s: NSScreen) {
        let g = Grid(size: s.frame.size, dock: max(24, s.visibleFrame.minY - s.frame.minY)), sc = s.backingScaleFactor
        let fresh = g.size != m.grid.size || g.dock != m.grid.dock || sc != scale || tiles.isEmpty
        m.grid = g; scale = sc
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if fresh {
            Art.reset(); stage.frame = bounds; back.frame = bounds
            let h = g.font + 26, w = max(320, g.size.width * 0.19), r = CGRect(x: (g.size.width - w) / 2, y: g.top * 0.62 - h / 2, width: w, height: h), z = g.font + 2
            bar.frame = r
            for (l, n) in [(lens, "magnifyingglass"), (cross, "xmark.circle.fill")] {
                let i = NSImage(systemSymbolName: n, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: z, weight: .medium).applying(.init(hierarchicalColor: .white)))!, k = i.size
                l.contents = Art.draw(Int(k.width * sc), Int(k.height * sc)) { i.draw(in: NSRect(x: 0, y: 0, width: k.width * sc, height: k.height * sc)) }
                l.opacity = 0.7; l.frame = CGRect(x: n == "magnifyingglass" ? 14 : w - 14 - k.width, y: (h - k.height) / 2, width: k.width, height: k.height)
            }
            search.font = .systemFont(ofSize: z)
            search.placeholderAttributedString = NSAttributedString(string: L("Поиск", "Пошук", "Search"), attributes: [.foregroundColor: NSColor.white.withAlphaComponent(0.6), .font: NSFont.systemFont(ofSize: z)])
            let fh = ceil(z * 1.3); search.frame = CGRect(x: r.minX + 18 + z * 1.3, y: r.midY - fh / 2, width: w - 44 - z * 2.6, height: fh)
            name.font = .systemFont(ofSize: z + 10, weight: .semibold)
            none.frame = CGRect(x: 0, y: g.size.height * 0.42, width: g.size.width, height: 34)
        }
        let u = NSWorkspace.shared.desktopImageURL(for: s)
        if u != wall || back.contents == nil { wall = u; DispatchQueue.global(qos: .userInitiated).async { let i = Art.wallpaper(u); DispatchQueue.main.async { CATransaction.begin(); CATransaction.setDisableActions(true); self.back.contents = i; CATransaction.commit() } } }
        track.removeAllAnimations(); track.position = CGPoint(x: -CGFloat(m.page) * g.size.width, y: 0)
        CATransaction.commit()
        sync()
    }

    // MARK: рисование
    func sync(animated: Bool = false) {
        guard bounds.width > 0 else { return }
        CATransaction.begin(); defer { CATransaction.commit() }
        if animated && !calm { CATransaction.setAnimationDuration(0.26); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)) } else { CATransaction.setDisableActions(true) }
        let g = m.grid, asking = !m.query.isEmpty
        // Страницы
        fill(track, &tiles, m.pages.enumerated().flatMap { p, l in l.enumerated().map { ($1, CGPoint(x: g.center($0).x + CGFloat(p) * g.size.width, y: g.center($0).y)) } })
        track.isHidden = asking; track.opacity = m.open == nil ? 1 : 0
        // Поиск
        fill(list, &inList, asking ? m.found.enumerated().map { (Slot(id: $1.path, folder: nil, items: [$1.path]), g.center($0)) } : [])
        list.isHidden = !asking; none.isHidden = !asking || !m.found.isEmpty; cross.isHidden = !asking
        if search.stringValue != m.query { search.stringValue = m.query }
        // Папка
        if let f = m.folder {
            let r = g.panel(f.items.count), new = openId != f.id
            if new { commitName(); openId = f.id; name.stringValue = f.folder ?? ""; inBox.values.forEach { $0.removeFromSuperlayer() }; inBox = [:] }
            let q = { self.boxPlate.frame = r }
            if new { CATransaction.begin(); CATransaction.setDisableActions(true); q(); CATransaction.commit() } else { q() }
            fill(box, &inBox, f.items.prefix(35).enumerated().map { (Slot(id: $1, folder: nil, items: [$1]), g.inner($0, f.items.count)) })
            let h = ceil(name.font!.pointSize * 1.35), w = min(r.width, 560); name.frame = CGRect(x: r.midX - w / 2, y: r.minY - h - 8, width: w, height: h); name.isHidden = false
            box.isHidden = false; box.opacity = 1
            if new, animated, !calm {
                let a = CABasicAnimation(keyPath: "transform"), c = CGPoint(x: r.midX, y: r.midY)
                a.fromValue = CATransform3DConcat(CATransform3DMakeScale(0.88, 0.88, 1), CATransform3DMakeTranslation(c.x * 0.12, c.y * 0.12, 0))
                a.duration = 0.22; a.timingFunction = CAMediaTimingFunction(name: .easeOut); box.add(a, forKey: "in")
                let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0; o.duration = 0.16; box.add(o, forKey: "fade")
            }
        } else if openId != nil { commitName(); openId = nil; name.isHidden = true; box.isHidden = true }
        // Точки
        let n = m.pages.count
        if dots.sublayers?.count ?? 0 != n { dots.sublayers?.forEach { $0.removeFromSuperlayer() }; for _ in 0..<n { let d = CALayer(); d.backgroundColor = .white; d.cornerRadius = 5; dots.addSublayer(d) } }
        for (i, d) in (dots.sublayers ?? []).enumerated() { d.frame = dot(i).insetBy(dx: 8, dy: 8) }
        dots.isHidden = asking || m.open != nil
        // Плитка под мышью
        if let d = m.drag { if carried == nil { let t = Tile(); t.zPosition = 10; t.transform = CATransform3DMakeScale(1.12, 1.12, 1); t.set(d, m, scale, label: false); stage.layer!.addSublayer(t); carried = t } }
        else if let c = carried { c.removeFromSuperlayer(); carried = nil }
        showNotice(); showNews(); marks(); access()
        let first = (m.pages.indices.contains(m.page) ? m.pages[m.page] : []).flatMap { $0.items.prefix(9) }
        Art.load(first) { self.sync() }; Art.load(Array(m.apps.keys)) { self.sync() }
    }
    private func fill(_ host: CALayer, _ have: inout [String: Tile], _ want: [(Slot, CGPoint)]) {
        var live = Set<String>()
        for (s, p) in want {
            live.insert(s.id)
            let t = have[s.id] ?? Tile(), new = have[s.id] == nil
            t.set(s, m, scale)
            if new { CATransaction.begin(); CATransaction.setDisableActions(true); t.position = p; host.addSublayer(t); CATransaction.commit(); have[s.id] = t } else if t.position != p { t.position = p }
        }
        for (k, t) in have where !live.contains(k) { t.removeFromSuperlayer(); have[k] = nil }
    }
    /// Выделение, нажатие, цель для папки
    func marks() {
        CATransaction.begin(); CATransaction.setAnimationDuration(0.15); defer { CATransaction.commit() }
        let asking = !m.query.isEmpty
        func one(_ t: Tile?, _ id: String, _ picked: Bool) {
            guard let t else { return }
            t.opacity = m.drag?.id == id ? 0 : 1; t.pic.opacity = m.pressed == id ? 0.6 : 1
            if t.glow.isHidden == picked { t.glow.isHidden = !picked }
            let goal = m.merge == id, k: CGFloat = goal ? 1.16 : 1
            if t.plate.transform.m11 != k { t.plate.transform = CATransform3DMakeScale(k, k, 1); if t.pic.transform.m11 != 0.7 || !goal { let f = m.find(id).map { m.pages[$0.0][$0.1].folder != nil } ?? false; let q: CGFloat = goal && !f ? 0.7 : 1; t.pic.transform = CATransform3DMakeScale(q, q, 1); t.plate.isHidden = !goal && !f } }
        }
        for (p, l) in m.pages.enumerated() { for (i, s) in l.enumerated() { one(tiles[s.id], s.id, m.pick == i && p == m.page && m.open == nil && !asking) } }
        for (i, x) in (m.folder?.items ?? []).enumerated() { one(inBox[x], x, m.pick == i) }
        for (i, a) in m.found.enumerated() { one(inList[a.path], a.path, m.pick == i) }
        for (i, d) in (dots.sublayers ?? []).enumerated() { d.opacity = i == m.page ? 0.95 : 0.35 }
    }

    // MARK: движение
    func carry(_ p: CGPoint) { CATransaction.begin(); CATransaction.setDisableActions(true); carried?.position = p; CATransaction.commit() }
    func slide(_ x: CGFloat) {
        if !sliding { sliding = true; grab = track.animation(forKey: "go") == nil ? 0 : (track.presentation()?.position.x ?? x) - track.position.x; track.removeAnimation(forKey: "go") }
        CATransaction.begin(); CATransaction.setDisableActions(true); track.position = CGPoint(x: x + grab, y: 0); CATransaction.commit()
    }
    func settle() {
        let to = -CGFloat(m.page) * m.grid.size.width, from = track.presentation()?.position.x ?? track.position.x
        sliding = false
        CATransaction.begin(); CATransaction.setDisableActions(true); track.position = CGPoint(x: to, y: 0); CATransaction.commit()
        if !calm, abs(from - to) > 0.5 {
            let a = CASpringAnimation(keyPath: "position.x"); a.fromValue = from; a.toValue = to; a.mass = 1; a.stiffness = 300; a.damping = 33; a.duration = a.settlingDuration
            a.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120); track.add(a, forKey: "go")
        }
        marks(); access()
    }
    private func dot(_ i: Int) -> CGRect { let n = CGFloat(m.pages.count), s: CGFloat = 26; return CGRect(x: m.grid.size.width / 2 - n * s / 2 + CGFloat(i) * s, y: m.grid.size.height - m.grid.dock - 37, width: s, height: s) }

    // MARK: мышь и текст
    private func at(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    override func mouseDown(with e: NSEvent) {
        let p = at(e); began = nil
        if !pill.isHidden, pill.frame.contains(p) { onNotice(); return }
        if !card.isHidden, card.frame.contains(p) { readNews(); return }
        if bar.frame.contains(p) { if !m.query.isEmpty, p.x > bar.frame.maxX - 40 { m.query = "" }; focusSearch(); return }
        if m.query.isEmpty, m.open == nil, let i = m.pages.indices.first(where: { dot($0).contains(p) }) { m.go(i); return }
        if naming { focusSearch() }
        began = p; m.dragChanged(p, p)
    }
    override func mouseDragged(with e: NSEvent) { if let b = began { m.dragChanged(at(e), b) } }
    override func mouseUp(with e: NSEvent) { if let b = began { began = nil; m.dragEnded(at(e), b) } }
    var naming: Bool { name.currentEditor() != nil }
    func focusSearch() { if search.currentEditor() == nil { window?.makeFirstResponder(search) }; search.currentEditor()?.selectedRange = NSRange(location: search.stringValue.count, length: 0) }
    func controlTextDidChange(_ n: Notification) { if n.object as? NSTextField === search { m.query = search.stringValue } }
    func controlTextDidEndEditing(_ n: Notification) { if n.object as? NSTextField === name { commitName() } }
    private func commitName() { if let o = openId { m.rename(o, name.stringValue) } }

    private func access() {
        guard NSWorkspace.shared.isVoiceOverEnabled || !spots.isEmpty || wanted else { return }
        spots = make()
    }
    private var spots: [Spot] = [], wanted = false
    override func accessibilityChildren() -> [Any]? { if !wanted { wanted = true; spots = make() }; return spots + [search] + (name.isHidden ? [] : [name]) }
    override func isAccessibilityElement() -> Bool { false }
    private func make() -> [Spot] {
        func one(_ t: String, _ r: CGRect, _ f: @escaping () -> Void) -> Spot { let s = Spot(); s.setAccessibilityRole(.button); s.setAccessibilityLabel(t); s.setAccessibilityParent(self); s.setAccessibilityFrameInParentSpace(CGRect(x: r.minX, y: bounds.height - r.maxY, width: r.width, height: r.height)); s.act = f; return s }
        let top = pill.isHidden ? [] : [one(notice ?? "", pill.frame) { self.onNotice() }]
        let note = card.isHidden ? [] : [one(([News.title] + news).joined(separator: ". ") + ". " + L("Закрыть", "Закрити", "Close"), card.frame) { self.readNews() }]
        let g = m.grid, k = CGSize(width: g.icon * 1.1, height: g.cell.height * 0.9)
        let r = { (c: CGPoint) in CGRect(x: c.x - k.width / 2, y: c.y - k.height / 2, width: k.width, height: k.height) }
        let one1 = { (p: String, c: CGPoint) in one(self.m.apps[p]?.name ?? "", r(c)) { self.m.launch(p) } }
        if !m.query.isEmpty { return m.found.enumerated().map { one1($1.path, g.center($0)) } }
        if let f = m.folder { return f.items.enumerated().map { one1($1, g.inner($0, f.items.count)) } }
        return top + note + (m.pages.indices.contains(m.page) ? m.pages[m.page] : []).enumerated().map { i, s in one(m.title(s), r(g.center(i))) { self.m.press(s) } }
            + m.pages.indices.map { i in one(L("Страница", "Сторінка", "Page") + " \(i + 1)", dot(i)) { self.m.go(i) } }
    }
}

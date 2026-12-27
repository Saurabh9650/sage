// Start-up, window, menu bar icon and global keys.
import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox

final class HUDPanel: NSPanel { var typing = true; override var canBecomeKey: Bool { typing } }

final class AppDelegate: NSObject, NSApplicationDelegate {
    var board: AnyCancellable?
    let core = Core(); var panel: HUDPanel!, item: NSStatusItem!, hot: EventHotKeyRef?, hot2: EventHotKeyRef?, lastEsc = Date.distantPast, side = UserDefaults.standard.integer(forKey: "side"), placing = false, snap: Timer?, glass: NSPanel!, travel: CGFloat = 0, travelAt = Date()

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = HUDPanel(contentRect: CGRect(x: 0, y: 0, width: 420, height: 680), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true; panel.isMovableByWindowBackground = true; panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: Root(core: core))
        core.layout = { [weak self] in self?.place() }
        core.reveal = { [weak self] in guard let s = self, !s.panel.isVisible else { return }; s.core.compact = true; s.place(); s.panel.orderFrontRegardless() }
        core.passThrough = { [weak self] p in guard let s = self else { return }
            guard let p else { s.panel.ignoresMouseEvents = false; return }
            let y = (NSScreen.screens.first?.frame.maxY ?? 0) - p.y; s.panel.ignoresMouseEvents = s.panel.frame.insetBy(dx: -4, dy: -4).contains(CGPoint(x: p.x, y: y)) }
        // While Sage works, its window must not hold the keyboard, or its typing would land in its own text box.
        core.release = { [weak self] in guard let p = self?.panel, p.isKeyWindow else { return }; p.typing = false; p.orderOut(nil); p.orderFrontRegardless(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { p.typing = true } }
        if let f = NSWorkspace.shared.frontmostApplication { core.hands.seen(f) }; if let f = NSWorkspace.shared.menuBarOwningApplication { core.hands.seen(f) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil) { [weak self] n in if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.core.hands.seen(a) } }
        let whole = (NSScreen.screens.first ?? NSScreen.main!).frame
        glass = NSPanel(contentRect: whole, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); glass.level = .screenSaver; glass.isOpaque = false; glass.backgroundColor = .clear; glass.hasShadow = false; glass.ignoresMouseEvents = true; glass.hidesOnDeactivate = false; glass.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        glass.contentView = NSHostingView(rootView: Overlay(b: core.board, frame: CGRect(origin: .zero, size: whole.size)))
        board = core.board.objectWillChange.sink { [weak self] _ in DispatchQueue.main.async { guard let s = self else { return }; let on = s.core.board.glow || !s.core.board.marks.isEmpty; if on != s.glass.isVisible { if on { s.glass.setFrame((NSScreen.screens.first ?? NSScreen.main!).frame, display: false); s.glass.orderFrontRegardless() } else { s.glass.orderOut(nil) } } } }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in self?.dropped() }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); item.button?.image = NSImage(systemSymbolName: "circle.hexagongrid.circle", accessibilityDescription: "Sage")
        let m = NSMenu(); m.addItem(withTitle: "Open Sage", action: #selector(showFull), keyEquivalent: ""); m.addItem(withTitle: "Talk (Control Space)", action: #selector(talk), keyEquivalent: ""); m.addItem(withTitle: "Stop everything", action: #selector(stopAll), keyEquivalent: ""); m.addItem(.separator()); m.addItem(withTitle: "Quit Sage", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); item.menu = m
        edit(); hotkey(); watch(); core.compact = Core.Perms.now().all && !(Free.on && Free.shared.state != .ready); place(); core.begin()
        if ProcessInfo.processInfo.environment["SAGE_TEST"] == nil || ProcessInfo.processInfo.environment["SAGE_REAL"] != nil { panel.makeKeyAndOrderFront(nil) }
        if ProcessInfo.processInfo.environment["SAGE_TEST"] != nil { if ProcessInfo.processInfo.environment["SAGE_REAL"] != nil { NSApp.activate(ignoringOtherApps: true) }; Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { _ in Test.run(self) } }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.core.refresh() }
    }
    func applicationWillTerminate(_ n: Notification) { core.brain.quit(); Free.shared.shut() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { showFull(); return false }

    /// The bar sits at the top centre; drag it to either top corner. The full window sits at the right.
    func place() {
        let sc = panel.screen ?? NSScreen.main ?? NSScreen.screens[0], v = sc.visibleFrame; var f: CGRect
        if core.compact { let w: CGFloat = 560, h = max(62, core.stripHeight), x = side < 0 ? v.minX + 14 : side > 0 ? v.maxX - w - 14 : v.midX - w / 2; f = CGRect(x: x, y: v.maxY - h - 10, width: w, height: h) }
        else { let h = min(680, v.height - 20); f = CGRect(x: v.maxX - 442, y: v.midY - h / 2, width: 420, height: h) }
        placing = true; panel.setFrame(f, display: true); panel.invalidateShadow(); placing = false
    }
    func dropped() { guard core.compact, !placing else { return }; snap?.invalidate(); snap = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] t in guard let s = self, NSEvent.pressedMouseButtons == 0 else { return }; t.invalidate()
        let v = (s.panel.screen ?? NSScreen.screens[0]).visibleFrame, k = (s.panel.frame.midX - v.minX) / v.width; s.side = k < 0.36 ? -1 : k > 0.64 ? 1 : 0; UserDefaults.standard.set(s.side, forKey: "side"); s.place() } }
    @objc func showFull() { core.compact = false; place(); panel.makeKeyAndOrderFront(nil) }
    @objc func hideHUD() { core.stop(); core.setLive(false); core.board.marks = []; core.answer = ""; panel.orderOut(nil) }
    /// Control Space: open and start listening. Again: stop listening.
    @objc func talk() { if panel.isVisible { core.talk() } else { core.compact = core.perms.all; place(); core.setLive(true) }; if !core.working { panel.makeKeyAndOrderFront(nil) } }
    @objc func stopAll() { core.stop() }

    /// Cut, copy and paste need an Edit menu even when no menu bar shows.
    func edit() { let main = NSMenu(), i = NSMenuItem(), e = NSMenu(title: "Edit"); for (t, a, k) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] { e.addItem(withTitle: t, action: Selector((a)), keyEquivalent: k) }; i.submenu = e; main.addItem(NSMenuItem()); main.addItem(i); NSApp.mainMenu = main }
    func hotkey() {
        var t = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, p in let d = Unmanaged<AppDelegate>.fromOpaque(p!).takeUnretainedValue(); DispatchQueue.main.async { d.talk() }; return noErr }, 1, &t, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), EventHotKeyID(signature: 0x4A525653, id: 2), GetApplicationEventTarget(), 0, &hot2)
        if RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey), EventHotKeyID(signature: 0x4A525653, id: 1), GetApplicationEventTarget(), 0, &hot) != noErr { core.lines.append(Line(who: .trouble, text: "Another app already uses Control Space, so use Option Space.")) }
    }
    func watch() {
        let see: (NSEvent) -> Void = { [weak self] e in guard let s = self, e.cgEvent?.getIntegerValueField(.eventSourceUserData) != Hands.tag else { return }
            if e.type == .keyDown { if e.keyCode == 53 { if Date().timeIntervalSince(s.lastEsc) < 1 { s.core.stop() }; s.lastEsc = Date() } else { s.core.takeover() } }
            else { s.core.hands.userMoved(); if Date().timeIntervalSince(s.travelAt) > 0.5 { s.travel = 0; s.travelAt = Date() }; s.travel += abs(e.deltaX) + abs(e.deltaY); if e.type == .leftMouseDown || s.travel > 70 { s.travel = 0; s.core.takeover() } } }
        let mask: NSEvent.EventTypeMask = [.keyDown, .mouseMoved, .leftMouseDown, .leftMouseDragged, .scrollWheel]
        NSEvent.addGlobalMonitorForEvents(matching: mask, handler: see)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in if e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "d" { if self?.core.paused == true { self?.core.resume() }; self?.core.talk(); return nil }
            if e.keyCode == 53 { see(e) }; return e }
    }
}
UserDefaults.standard.register(defaults: ["askFirst": true])      // risky steps ask first until you switch that off
let app = NSApplication.shared, delegate = AppDelegate()
app.delegate = delegate; app.setActivationPolicy(.accessory); app.run()

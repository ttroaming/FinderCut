import AppKit
import ApplicationServices
import ServiceManagement

private enum Key { static let x: Int64 = 7, c: Int64 = 8, v: Int64 = 9 }

/// 诊断日志：只记录访达里这几个快捷键的处理过程，不含文件名。每次启动清空。
private enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/FinderCut.log")
    static let handle: FileHandle? = {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return try? FileHandle(forWritingTo: url)
    }()
    static func write(_ text: String) {
        let time = Date().formatted(.iso8601.time(includingFractionalSeconds: true))
        try? handle?.write(contentsOf: Data("\(time) \(text)\n".utf8))
    }
}

/// 让访达执行命令的途径：改写用户按下的真实按键；不起作用时直接触发访达菜单。
private enum Route { case rewrite, menu }

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let finderID = "com.apple.finder"
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let cut = CutState(
        changeCount: { NSPasteboard.general.changeCount },
        hasFiles: { NSPasteboard.general.types?.contains(.fileURL) ?? false })
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var enabled = true
    private var shownIcon = ""
    private var route = Route.rewrite
    private var cutID = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        if !AXIsProcessTrusted() { requestPermission() }
        refresh()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: 状态

    @objc private func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// 权限给了就启动监听；权限被收回或停用就立即拆掉，避免卡住键盘。
    private func refresh() {
        let wanted = enabled && AXIsProcessTrusted()
        if wanted && tap == nil { startTap() }
        if !wanted && tap != nil { stopTap() }
        let icon = tap == nil ? "exclamationmark.triangle"
            : cut.isActive ? "scissors.circle.fill" : "scissors"
        if icon != shownIcon {
            shownIcon = icon
            Log.write("图标 \(icon)")
            statusItem.button?.image = NSImage(systemSymbolName: icon, accessibilityDescription: "剪切助手")
        }
    }

    private func startTap() {
        let callback: CGEventTapCallBack = { _, type, event, info in
            let me = Unmanaged<AppDelegate>.fromOpaque(info!).takeUnretainedValue()
            return me.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func stopTap() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        cut.clear()
    }

    // MARK: 按键处理

    /// 返回 true 表示吞掉原按键。
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.write("监听被系统暂停，已恢复")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        let mods = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard mods == .maskCommand, key == Key.x || key == Key.c || key == Key.v,
              let finder = NSWorkspace.shared.frontmostApplication,
              finder.bundleIdentifier == finderID else { return false }
        let pid = finder.processIdentifier
        if isTyping(pid) { return false }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

        switch key {
        case Key.x:
            guard !isRepeat else { return true }
            cut.beginCut()
            cutID += 1
            Log.write("⌘X → 拷贝，途径 \(route)")
            verifyCopy(cutID, pid)
            if route == .menu {
                DispatchQueue.main.async { self.pressMenu("C", modifiers: 0, pid) }
                return true
            }
            event.setIntegerValueField(.keyboardEventKeycode, value: Key.c)
            var c: UniChar = 0x63
            event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &c)
            return false
        case Key.c:
            cut.clear()
            return false
        default:
            guard !isRepeat else { return false }
            guard cut.isActive else { Log.write("⌘V：没有有效的剪切，普通粘贴"); return false }
            cut.clear()
            Log.write("⌘V → 移动，途径 \(route)")
            if route == .menu {
                // ⌥⌘V 对应的“将项目移到这里”
                DispatchQueue.main.async { self.pressMenu("V", modifiers: 2, pid) }
                return true
            }
            event.flags.insert(.maskAlternate)
            return false
        }
    }

    /// 剪贴板没变化，说明访达没执行拷贝（或没选中文件），改用菜单再试一次。重复拷贝是无害的。
    private func verifyCopy(_ id: Int, _ pid: pid_t, retried: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, id == self.cutID else { return }
            if !self.cut.isWaitingForCopy {
                Log.write("拷贝结果：剪切有效=\(self.cut.isActive)")
                if retried, self.cut.isActive { self.route = .menu }
                self.refresh()
            } else if self.route == .rewrite, !retried,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                Log.write("剪贴板没变化，改用菜单")
                self.pressMenu("C", modifiers: 0, pid)
                self.verifyCopy(id, pid, retried: true)
            } else {
                Log.write("拷贝失败：剪贴板没有变化（可能没选中文件）")
            }
        }
    }

    /// 按快捷键查找访达菜单项并触发，不依赖系统语言。modifiers：0 为 ⌘，2 为 ⌥⌘。
    private func pressMenu(_ char: String, modifiers: Int, _ pid: pid_t) {
        func get(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
        }
        func children(_ e: AXUIElement) -> [AXUIElement] { get(e, "AXChildren") as? [AXUIElement] ?? [] }
        let finder = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(finder, 1)
        guard let bar = get(finder, "AXMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else {
            Log.write("菜单：读不到访达菜单栏")
            return
        }
        for title in children(bar as! AXUIElement) {
            for item in children(title).flatMap(children)
            where (get(item, "AXMenuItemCmdChar") as? String)?.uppercased() == char
                && (get(item, "AXMenuItemCmdModifiers") as? Int) == modifiers {
                let on = get(item, "AXEnabled") as? Bool
                let result = AXUIElementPerformAction(item, kAXPressAction as CFString)
                Log.write("菜单 \(char)/\(modifiers)：可用=\(on.map(String.init) ?? "未知")，结果码 \(result.rawValue)")
                return
            }
        }
        Log.write("菜单 \(char)/\(modifiers)：没找到")
    }

    /// 正在改文件名、用搜索框，或在聚焦搜索里打字时，不插手。
    private func isTyping(_ finderPID: pid_t) -> Bool {
        let roots = [AXUIElementCreateSystemWide(), AXUIElementCreateApplication(finderPID)]
        for root in roots {
            AXUIElementSetMessagingTimeout(root, 0.2)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &value) == .success,
                  let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { continue }
            let element = value as! AXUIElement
            var pid: pid_t = 0
            AXUIElementGetPid(element, &pid)
            AXUIElementSetMessagingTimeout(element, 0.2)
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
            let name = role as? String ?? "未知"
            let typing = ["AXTextField", "AXTextArea", "AXComboBox"].contains(name)
            Log.write("焦点 \(name)，属于访达=\(pid == finderPID)，视为打字=\(typing)")
            return typing
        }
        Log.write("读不到焦点，按文件操作处理")
        return false
    }

    // MARK: 菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
        }
        if !AXIsProcessTrusted() {
            add("需要授权才能工作，点这里授权…", #selector(requestPermission))
            menu.addItem(.separator())
        }
        add("启用", #selector(toggleEnabled), on: enabled)
        add("登录时自动启动", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("退出剪切助手", #selector(quit))
    }

    @objc private func toggleEnabled() { enabled.toggle(); refresh() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

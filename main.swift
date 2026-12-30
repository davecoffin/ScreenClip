import AppKit
import Carbon.HIToolbox
import ServiceManagement

// Change the shortcut here. macOS 27 itself uses ⌘⇧3 through ⌘⇧7.
let hotKeyCode = kVK_ANSI_2
let hotKeyModifiers = cmdKey | shiftKey
let hotKeyLabel = "⌘⇧2"

/// Clips are kept this long so a pasted file still exists, then cleaned up.
let keepClipsFor: TimeInterval = 7 * 24 * 60 * 60

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    enum State { case idle, selecting, starting, recording, finishing }
    var state = State.idle { didSet { updateStatusItem() } }

    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    var selector: Selector?
    var recorder: Recorder?
    var border: NSPanel?
    var stopRequested = false
    var startedAt = Date()
    var timer: Timer?
    var escHotKey: EventHotKeyRef?
    let clipsFolder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ScreenClip", isDirectory: true)

    func applicationDidFinishLaunching(_ note: Notification) {
        menu.addItem(NSMenuItem(title: "Record Selection  \(hotKeyLabel)", action: #selector(toggle), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Show Recent Clips", action: #selector(showClips), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(NSMenuItem(title: "Quit ScreenClip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        menu.delegate = self
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 0, weight: .regular)
        statusItem.button?.imagePosition = .imageLeading
        updateStatusItem()

        installHotKeyHandler()
        if registerHotKey(hotKeyCode, hotKeyModifiers, id: 1) == nil {
            alert("Couldn't register \(hotKeyLabel)", "Another app is probably using it. You can still record from the menu bar icon.")
        }
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
    }

    // MARK: Flow

    @objc func toggle() {
        switch state {
        case .idle: beginSelection()
        case .selecting: cancelSelection()
        case .starting: stopRequested = true
        case .recording: stop()
        case .finishing: break
        }
    }

    func beginSelection() {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            alert("ScreenClip needs screen recording permission",
                  "Turn on ScreenClip in System Settings › Privacy & Security › Screen Recording, then reopen it.")
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            return
        }
        state = .selecting
        escHotKey = registerHotKey(kVK_Escape, 0, id: 2)
        selector = Selector { [weak self] selection in
            // Let the mouse event finish before tearing its window down.
            DispatchQueue.main.async {
                guard let self, self.state == .selecting else { return }
                self.cancelSelection()
                if let (screen, rect) = selection { self.record(screen, rect) }
            }
        }
    }

    func cancelSelection() {
        if let escHotKey { UnregisterEventHotKey(escHotKey) }
        escHotKey = nil
        selector?.close()
        selector = nil
        state = .idle
    }

    func record(_ screen: NSScreen, _ rect: CGRect) {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return }
        state = .starting
        stopRequested = false
        border = borderPanel(screen: screen, rect: rect)
        border?.orderFrontRegardless()

        let recorder = Recorder()
        self.recorder = recorder
        Task { @MainActor in
            do {
                let url = try self.newClipURL()
                try await recorder.start(displayID: id, rect: rect, to: url) { error in self.finished(url, error) }
                guard self.state == .starting else { return }
                self.startedAt = Date()
                self.state = .recording
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in self.updateStatusItem() }
                if self.stopRequested { self.stop() }
            } catch {
                self.finished(nil, error)
            }
        }
    }

    func stop() {
        state = .finishing
        recorder?.stop()
    }

    func finished(_ url: URL?, _ error: Error?) {
        guard state != .idle else { return }
        timer?.invalidate()
        timer = nil
        border?.orderOut(nil)
        border = nil
        recorder = nil
        state = .idle
        guard let url, error == nil else {
            alert("Recording failed", error?.localizedDescription ?? "Unknown error")
            return
        }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.writeObjects([url as NSURL]) else {
            alert("Couldn't copy the recording", "It's saved at \(url.path)")
            return
        }
        NSSound(named: "Glass")?.play()
        statusItem.button?.image = icon("checkmark.circle.fill")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.updateStatusItem() }
    }

    func newClipURL() throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: clipsFolder, withIntermediateDirectories: true)
        for old in try fm.contentsOfDirectory(at: clipsFolder, includingPropertiesForKeys: [.contentModificationDateKey])
        where old.pathExtension == "mp4" {
            if let date = try? old.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               -date.timeIntervalSinceNow > keepClipsFor { try? fm.removeItem(at: old) }
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return clipsFolder.appendingPathComponent("Screen Recording \(f.string(from: Date())).mp4")
    }

    // MARK: Menu bar

    func icon(_ name: String) -> NSImage? { NSImage(systemSymbolName: name, accessibilityDescription: "ScreenClip") }

    func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let active = state == .starting || state == .recording || state == .finishing
        statusItem.menu = active ? nil : menu   // while recording, a click stops instead of opening the menu
        button.image = icon(active ? "stop.circle.fill" : "record.circle")
        button.contentTintColor = active ? .systemRed : nil
        let s = Int(Date().timeIntervalSince(startedAt))
        button.title = state == .recording ? String(format: " %d:%02d", s / 60, s % 60) : ""
    }

    func menuWillOpen(_ menu: NSMenu) { loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off }

    @objc func showClips() {
        try? FileManager.default.createDirectory(at: clipsFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(clipsFolder)
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { alert("Couldn't change Open at Login", error.localizedDescription) }
    }

    func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    // MARK: Hotkeys (Carbon: the only global shortcut API that needs no Accessibility permission)

    func registerHotKey(_ key: Int, _ modifiers: Int, id: UInt32) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: 0x53434C50, id: id)   // 'SCLP'
        let status = RegisterEventHotKey(UInt32(key), UInt32(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &ref)
        return status == noErr ? ref : nil
    }

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = id.id
            DispatchQueue.main.async {
                if pressed == 1 { app.toggle() }
                else if app.state == .selecting { app.cancelSelection() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

let app = App()
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.delegate = app
NSApplication.shared.run()

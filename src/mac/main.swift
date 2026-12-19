// ==============================================================================
//  Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.
//  (macOS)
//  Version: 0.0.0-dev
//  Author: Ahmed Samy El-khouly
//  Copyright (c) 2026 Ahmed Samy El-khouly
//  License: MIT
//
//  A menu bar app: no Dock icon, no window at launch. It needs the
//  Accessibility permission to send keystrokes; the global hotkey itself works
//  without it, because it goes through Carbon's RegisterEventHotKey.
// ==============================================================================

import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Stamped by scripts/version.sh from the git tag, so the number in the app is
/// the number that was built. The literal below is only what an unstamped
/// source tree reports.
let ClipTypeVersion = "0.0.0-dev"

// MARK: - Localisation

enum L {
    static var lang: String {
        let value = UserDefaults.standard.string(forKey: "language") ?? "EN"
        return value == "AR" ? "AR" : "EN"
    }

    static var isRTL: Bool { lang == "AR" }

    private static let table: [String: [String: String]] = [
        "EN": [
            "app.name": "ClipType",
            "menu.stop": "Stop Typing",
            "menu.settings": "Settings…",
            "menu.quit": "Quit ClipType",
            "status.ready": "Ready",
            "status.typing": "Typing",
            "ax.statusLabel": "ClipType",
            "ax.statusHelp": "Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.",
            "ax.menuStatus": "Status: {1}",
            "ax.typeHelp": "Types the clipboard into the frontmost app, one character at a time.",
            "ax.stopHelp": "Stops the run that is in progress.",
            "ax.typeWithShortcut": "Type Clipboard Now ({1})",
            "ax.settings.delay": "Base delay in milliseconds",
            "ax.settings.maxDelay": "Maximum random delay in milliseconds",
            "ax.settings.hotkey": "Typing shortcut",
            "ax.settings.language": "Interface language",
            "ax.settings.recordHelp": "Activates shortcut recording. Press the keys you want to use, then let go.",
            "ax.settings.version": "ClipType version %@",
            "settings.title": "ClipType - Settings",
            "settings.delay": "Base delay (ms)",
            "settings.maxDelay": "Random max delay (ms)",
            "settings.random": "Randomised timing",
            "settings.smart": "Pause after punctuation",
            "settings.wipe": "Clear clipboard after typing",
            "settings.trim": "Trim leading and trailing whitespace",
            "settings.sounds": "Sounds",
            "settings.speak": "Announce start with speech",
            "settings.language": "Interface language",
            "settings.hotkey": "Shortcut",
            "settings.recording": "Press the keys…",
            "settings.save": "Save",
            "settings.cancel": "Cancel",
            "alert.hotkeyTitle": "Shortcut unavailable",
            "alert.hotkeyBody": "macOS did not accept that shortcut, probably because another app uses it. The previous shortcut is still active.",
            "alert.axTitle": "ClipType needs Accessibility access",
            "alert.axBody": "To type into other apps, ClipType must be allowed to control this computer.\n\nOpen System Settings > Privacy & Security > Accessibility and switch ClipType on, then try again.",
            "alert.axOpen": "Open Settings",
            "alert.axLater": "Later",
            "alert.empty": "The clipboard is empty.",
            "speak.start": "Typing %d characters into %@",
            "speak.done": "Done",
            "speak.stopped": "Stopped"
        ],
        "AR": [
            "app.name": "ClipType",
            "menu.stop": "إيقاف الكتابة",
            "menu.settings": "الإعدادات…",
            "menu.quit": "خروج",
            "status.ready": "جاهز",
            "status.typing": "جارٍ الكتابة",
            "ax.statusLabel": "ClipType",
            "ax.statusHelp": "يكتب نص الحافظة مفتاحًا واحدًا في كل مرة، مع توقفات تشبه الكتابة البشرية، فيصل النص إلى الحقول التي تمنع اللصق وإلى المحررات التي تحتاج ضغطات مفاتيح حقيقية.",
            "ax.menuStatus": "الحالة: {1}",
            "ax.typeHelp": "يكتب محتوى الحافظة في البرنامج النشط، حرفًا حرفًا.",
            "ax.stopHelp": "يوقف الكتابة الجارية.",
            "ax.typeWithShortcut": "اكتب محتوى الحافظة الآن ({1})",
            "ax.settings.delay": "سرعة الكتابة الأساسية بالمللي ثانية",
            "ax.settings.maxDelay": "أقصى تأخير للكتابة العشوائية بالمللي ثانية",
            "ax.settings.hotkey": "اختصار لوحة المفاتيح",
            "ax.settings.language": "لغة الواجهة",
            "ax.settings.recordHelp": "يبدأ تسجيل اختصار. اضغط المفاتيح التي تريدها ثم أفلتها.",
            "ax.settings.version": "إصدار ClipType %@",
            "settings.title": "ClipType - الإعدادات",
            "settings.delay": "سرعة الكتابة الأساسية (مللي ثانية)",
            "settings.maxDelay": "أقصى تأخير للكتابة العشوائية (مللي ثانية)",
            "settings.random": "تفعيل الكتابة العشوائية (تخطي حماية الروبوتات)",
            "settings.smart": "توقف قصير عند علامات الترقيم يحاكي الكتابة البشرية (Smart Punctuation)",
            "settings.wipe": "مسح الحافظة أمنيًا بعد الانتهاء (Secure Wipe)",
            "settings.trim": "حذف المسافات الزائدة من الأطراف",
            "settings.sounds": "تفعيل الأصوات",
            "settings.speak": "الإعلان الصوتي عند البداية والانتهاء",
            "settings.language": "لغة الواجهة",
            "settings.hotkey": "اختصار لوحة المفاتيح",
            "settings.recording": "اضغط المفاتيح…",
            "settings.save": "حفظ",
            "settings.cancel": "إلغاء",
            "alert.hotkeyTitle": "الاختصار غير متاح",
            "alert.hotkeyBody": "لم يقبل macOS هذا الاختصار، غالبًا لأن برنامجًا آخر يستخدمه. الاختصار السابق لا يزال يعمل.",
            "alert.axTitle": "ClipType يحتاج إذن الوصول",
            "alert.axBody": "لكي يكتب داخل البرامج الأخرى يجب السماح له بالتحكم في هذا الجهاز.\n\nافتح إعدادات النظام > الخصوصية والأمان > إمكانية الوصول، وفعّل ClipType، ثم حاول مرة أخرى.",
            "alert.axOpen": "افتح الإعدادات",
            "alert.axLater": "لاحقًا",
            "alert.empty": "الحافظة فارغة.",
            "speak.start": "جارٍ كتابة %d حرفًا في %@",
            "speak.done": "تم",
            "speak.stopped": "تم الإيقاف"
        ]
    ]

    static func t(_ key: String) -> String {
        table[lang]?[key] ?? table["EN"]?[key] ?? key
    }
}

// MARK: - Logging

enum Log {
    static let path: URL = {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Logs")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("ClipType.log")
    }()

    /// A failed run that leaves no trace is impossible to diagnose, so every
    /// start, stop and error lands in ~/Library/Logs/ClipType.log.
    static func write(_ message: String) {
        // A fresh formatter per call: DateFormatter is not safe to share
        // between the typing queue and the main thread.
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = formatter.string(from: Date()) + "  " + message + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: path) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: path)
        }
    }
}

// MARK: - Settings

final class Settings {
    static let shared = Settings()

    var baseDelay: Double = 50
    var maxDelay: Double = 150
    var randomTiming = false
    var smartPunctuation = false
    var wipeClipboard = false
    var trimWhitespace = false
    var sounds = true
    var speakStatus = true
    var language = "EN"
    var hotkeyKeyCode: UInt32 = UInt32(kVK_ANSI_V)
    var hotkeyModifiers: UInt32 = UInt32(controlKey | optionKey | cmdKey)

    private let store = UserDefaults.standard

    private init() { load() }

    func load() {
        if store.object(forKey: "baseDelay") != nil { baseDelay = store.double(forKey: "baseDelay") }
        if store.object(forKey: "maxDelay") != nil { maxDelay = store.double(forKey: "maxDelay") }
        if store.object(forKey: "randomTiming") != nil { randomTiming = store.bool(forKey: "randomTiming") }
        if store.object(forKey: "smartPunctuation") != nil { smartPunctuation = store.bool(forKey: "smartPunctuation") }
        if store.object(forKey: "wipeClipboard") != nil { wipeClipboard = store.bool(forKey: "wipeClipboard") }
        if store.object(forKey: "trimWhitespace") != nil { trimWhitespace = store.bool(forKey: "trimWhitespace") }
        if store.object(forKey: "sounds") != nil { sounds = store.bool(forKey: "sounds") }
        if store.object(forKey: "speakStatus") != nil { speakStatus = store.bool(forKey: "speakStatus") }
        if let saved = store.string(forKey: "language") { language = saved }
        if store.object(forKey: "hotkeyKeyCode") != nil { hotkeyKeyCode = UInt32(store.integer(forKey: "hotkeyKeyCode")) }
        if store.object(forKey: "hotkeyModifiers") != nil { hotkeyModifiers = UInt32(store.integer(forKey: "hotkeyModifiers")) }
        // A corrupted value must never reach the typing loop.
        baseDelay = min(max(baseDelay, 0), 2000)
        maxDelay = min(max(maxDelay, 0), 5000)
        if maxDelay < baseDelay { maxDelay = baseDelay }
    }

    func save() {
        store.set(baseDelay, forKey: "baseDelay")
        store.set(maxDelay, forKey: "maxDelay")
        store.set(randomTiming, forKey: "randomTiming")
        store.set(smartPunctuation, forKey: "smartPunctuation")
        store.set(wipeClipboard, forKey: "wipeClipboard")
        store.set(trimWhitespace, forKey: "trimWhitespace")
        store.set(sounds, forKey: "sounds")
        store.set(speakStatus, forKey: "speakStatus")
        store.set(language, forKey: "language")
        store.set(Int(hotkeyKeyCode), forKey: "hotkeyKeyCode")
        store.set(Int(hotkeyModifiers), forKey: "hotkeyModifiers")
    }

    func describeHotkey() -> String {
        var parts = ""
        if hotkeyModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if hotkeyModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if hotkeyModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if hotkeyModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        return parts + KeyNames.name(for: hotkeyKeyCode)
    }
}

enum KeyNames {
    static func name(for code: UInt32) -> String {
        let map: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
            kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
            kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
            kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
            kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
            kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
            kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
            kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
            kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
            kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"
        ]
        return map[Int(code)] ?? "Key \(code)"
    }
}

// MARK: - Speech and announcements

enum Voice {
    /// One synthesizer for the life of the process. A temporary one is released
    /// as soon as the call returns, and releasing a synthesizer stops the
    /// utterance it started, so the announcement was cut off or never heard.
    private static let synthesizer = NSSpeechSynthesizer()

    static var voiceOverRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.VoiceOver" }
    }

    /// Speak through whatever is already talking to the user. With VoiceOver
    /// running the message is posted as an accessibility announcement, so it
    /// arrives in the user's own voice and queue instead of a second voice
    /// talking over the first. Without VoiceOver the system voice speaks, when
    /// the setting allows speech at all.
    static func announce(_ text: String, urgent: Bool = false) {
        guard !text.isEmpty else { return }
        if voiceOverRunning {
            let priority = urgent ? NSAccessibilityPriorityLevel.high.rawValue
                                  : NSAccessibilityPriorityLevel.medium.rawValue
            DispatchQueue.main.async {
                NSAccessibility.post(element: NSApp as Any,
                                     notification: .announcementRequested,
                                     userInfo: [.announcement: text, .priority: priority])
            }
            return
        }
        guard Settings.shared.speakStatus else { return }
        DispatchQueue.main.async { synthesizer.startSpeaking(text) }
    }
}

// MARK: - Typer

final class Typer {
    static let shared = Typer()

    private let queue = DispatchQueue(label: "com.ahmedsamy.cliptype.typing")
    private var stopRequested = false
    private let lock = NSLock()

    var onStateChange: ((String) -> Void)?

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return running
    }
    private var running = false

    func stop() {
        lock.lock()
        stopRequested = true
        lock.unlock()
    }

    private func shouldStop() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return stopRequested
    }

    /// Ask for the Accessibility permission, prompting once if it is missing.
    static func ensureAccessibility(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// The element that currently has keyboard focus, so a move to another
    /// field in the same window can stop the run.
    private static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value)
        guard status == .success, let element = value else { return nil }
        return (element as! AXUIElement)
    }

    func start() {
        lock.lock()
        if running {
            stopRequested = true
            lock.unlock()
            return
        }
        stopRequested = false
        running = true
        lock.unlock()

        onStateChange?("typing")
        queue.async { [weak self] in
            self?.run()
            self?.lock.lock()
            self?.running = false
            self?.lock.unlock()
            // The state change ends up in the menu bar, which AppKit only
            // tolerates on the main thread; this block runs on the typing
            // queue, so hand it over instead of touching the UI from here.
            DispatchQueue.main.async { self?.onStateChange?("ready") }
        }
    }

    private func beep(_ count: Int, gap: UInt32 = 60) {
        guard Settings.shared.sounds else { return }
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * Double(gap) / 1000.0) {
                NSSound.beep()
            }
        }
    }

    private func announce(_ text: String, urgent: Bool = false) {
        Voice.announce(text, urgent: urgent)
    }

    private func run() {
        let settings = Settings.shared

        guard Typer.ensureAccessibility(prompt: false) else {
            Log.write("Accessibility permission missing; nothing was typed")
            DispatchQueue.main.async {
                _ = Typer.ensureAccessibility(prompt: true)
                self.beep(3)
                let alert = NSAlert()
                alert.messageText = L.t("alert.axTitle")
                alert.informativeText = L.t("alert.axBody")
                alert.addButton(withTitle: L.t("alert.axOpen"))
                alert.addButton(withTitle: L.t("alert.axLater"))
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            return
        }

        let pasteboard = NSPasteboard.general
        guard var content = pasteboard.string(forType: .string) else {
            DispatchQueue.main.async { self.beep(2); self.announce(L.t("alert.empty")) }
            return
        }

        // A Windows clipboard holds CRLF; a stray CR would type as an extra Return.
        content = content.replacingOccurrences(of: "\r\n", with: "\n")
        content = content.replacingOccurrences(of: "\r", with: "\n")

        if settings.trimWhitespace {
            content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let characters = Array(content)
        guard !characters.isEmpty else {
            Log.write("Clipboard was empty" + (settings.trimWhitespace ? " after trimming" : ""))
            DispatchQueue.main.async { self.beep(2); self.announce(L.t("alert.empty")) }
            return
        }

        let destination = NSWorkspace.shared.frontmostApplication?.localizedName ?? "app"
        Log.write("Typing \(characters.count) characters into \(destination)")
        announce(String(format: L.t("speak.start"), characters.count, destination))

        // Give the user a moment to let go of the shortcut keys.
        usleep(300_000)

        let frontAtStart = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focusAtStart = Typer.focusedElement()

        let source = CGEventSource(stateID: .hidSystemState)
        let punctuation: Set<Character> = [".", ",", "?", "!", ":"]
        var typed = 0
        var stopped = false

        for character in characters {
            if shouldStop() { stopped = true; break }

            // Focus guard: another app came forward, or the caret moved to a
            // different field, means the text would land in the wrong place.
            if typed % 16 == 0 {
                if NSWorkspace.shared.frontmostApplication?.processIdentifier != frontAtStart {
                    stopped = true
                    break
                }
                if let start = focusAtStart, let now = Typer.focusedElement() {
                    if !CFEqual(start, now) {
                        stopped = true
                        break
                    }
                }
            }

            Typer.post(character, source: source)
            typed += 1

            var delayMs = settings.baseDelay
            if settings.smartPunctuation && punctuation.contains(character) {
                delayMs = max(delayMs, 400)
            } else if settings.randomTiming && settings.maxDelay > settings.baseDelay {
                delayMs = Double.random(in: settings.baseDelay...settings.maxDelay)
            }
            if delayMs > 0 {
                usleep(useconds_t(delayMs * 1000))
            }
        }

        if settings.wipeClipboard && !stopped {
            DispatchQueue.main.async { pasteboard.clearContents() }
        }

        if stopped {
            Log.write("Stopped after \(typed) of \(characters.count) characters")
            beep(2)
            announce(L.t("speak.stopped"))
        } else {
            Log.write("Finished \(typed) characters")
            beep(1)
            announce(L.t("speak.done"))
        }
    }

    /// Post one character as a key-down/key-up pair. Return and Tab go out as
    /// real keycodes, not as characters, so they behave like the keys.
    private static func post(_ character: Character, source: CGEventSource?) {
        if character == "\n" || character == "\r" {
            postKey(UInt16(kVK_Return), source: source)
            return
        }
        if character == "\t" {
            postKey(UInt16(kVK_Tab), source: source)
            return
        }
        let utf16 = Array(String(character).utf16)
        guard !utf16.isEmpty else { return }
        utf16.withUnsafeBufferPointer { buffer in
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
                down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                down.post(tap: .cghidEventTap)
            }
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                up.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                up.post(tap: .cghidEventTap)
            }
        }
    }

    private static func postKey(_ code: UInt16, source: CGEventSource?) {
        if let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) {
            down.post(tap: .cghidEventTap)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) {
            up.post(tap: .cghidEventTap)
        }
    }
}

// MARK: - Global hotkey (Carbon: works without Accessibility permission)

private var hotkeyHandlerRef: EventHandlerRef?
private var hotkeyRef: EventHotKeyRef?

private func clipTypeHotkeyHandler(_ callRef: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    HotkeyManager.shared.onPress?()
    return noErr
}

final class HotkeyManager {
    static let shared = HotkeyManager()
    var onPress: (() -> Void)?

    func register(keyCode: UInt32, modifiers: UInt32) -> Bool {
        unregister()

        if hotkeyHandlerRef == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                          eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), clipTypeHotkeyHandler, 1, &eventType, nil, &hotkeyHandlerRef)
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x434C5450), id: 1) // 'CLTP'
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotkeyRef)
        if status != noErr {
            hotkeyRef = nil
            return false
        }
        return true
    }

    func unregister() {
        if let ref = hotkeyRef {
            UnregisterEventHotKey(ref)
            hotkeyRef = nil
        }
    }
}

// MARK: - Settings window

final class SettingsWindowController: NSObject {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var delayField: NSTextField?
    private var maxDelayField: NSTextField?
    private var randomBox: NSButton?
    private var smartBox: NSButton?
    private var wipeBox: NSButton?
    private var trimBox: NSButton?
    private var soundsBox: NSButton?
    private var speakBox: NSButton?
    private var languagePopup: NSPopUpButton?
    private var hotkeyButton: NSButton?
    private var monitor: Any?
    private var pendingKeyCode: UInt32 = 0
    private var pendingModifiers: UInt32 = 0
    private var pendingLanguage = "EN"

    func show() {
        close()
        let settings = Settings.shared
        pendingKeyCode = settings.hotkeyKeyCode
        pendingModifiers = settings.hotkeyModifiers
        pendingLanguage = settings.language

        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 470),
                           styleMask: [.titled, .closable],
                           backing: .buffered,
                           defer: false)
        win.title = L.t("settings.title")
        win.isReleasedWhenClosed = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false

        func row(_ labelText: String, _ control: NSView) -> NSStackView {
            let label = NSTextField(labelWithString: labelText)
            label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            // The control carries the same words as its own accessibility
            // label, so the static text must not be read a second time.
            label.setAccessibilityElement(false)
            let rowStack = NSStackView(views: [label, control])
            rowStack.orientation = .horizontal
            rowStack.spacing = 8
            rowStack.alignment = .firstBaseline
            return rowStack
        }

        let delay = NSTextField(string: String(Int(settings.baseDelay)))
        delay.widthAnchor.constraint(equalToConstant: 80).isActive = true
        // Labelled on the control itself: VoiceOver then says "Base delay in
        // milliseconds, text field" instead of just "text field".
        delay.setAccessibilityLabel(L.t("ax.settings.delay"))
        delayField = delay
        stack.addArrangedSubview(row(L.t("settings.delay"), delay))

        let maxDelay = NSTextField(string: String(Int(settings.maxDelay)))
        maxDelay.widthAnchor.constraint(equalToConstant: 80).isActive = true
        maxDelay.setAccessibilityLabel(L.t("ax.settings.maxDelay"))
        maxDelayField = maxDelay
        stack.addArrangedSubview(row(L.t("settings.maxDelay"), maxDelay))

        let random = NSButton(checkboxWithTitle: L.t("settings.random"), target: nil, action: nil)
        random.state = settings.randomTiming ? .on : .off
        randomBox = random
        stack.addArrangedSubview(random)

        let smart = NSButton(checkboxWithTitle: L.t("settings.smart"), target: nil, action: nil)
        smart.state = settings.smartPunctuation ? .on : .off
        smartBox = smart
        stack.addArrangedSubview(smart)

        let wipe = NSButton(checkboxWithTitle: L.t("settings.wipe"), target: nil, action: nil)
        wipe.state = settings.wipeClipboard ? .on : .off
        wipeBox = wipe
        stack.addArrangedSubview(wipe)

        let trim = NSButton(checkboxWithTitle: L.t("settings.trim"), target: nil, action: nil)
        trim.state = settings.trimWhitespace ? .on : .off
        trimBox = trim
        stack.addArrangedSubview(trim)

        let sounds = NSButton(checkboxWithTitle: L.t("settings.sounds"), target: nil, action: nil)
        sounds.state = settings.sounds ? .on : .off
        soundsBox = sounds
        stack.addArrangedSubview(sounds)

        let speak = NSButton(checkboxWithTitle: L.t("settings.speak"), target: nil, action: nil)
        speak.state = settings.speakStatus ? .on : .off
        speakBox = speak
        stack.addArrangedSubview(speak)

        let language = NSPopUpButton(frame: .zero, pullsDown: false)
        language.addItems(withTitles: ["English", "العربية"])
        language.selectItem(at: settings.language == "AR" ? 1 : 0)
        language.target = self
        language.action = #selector(languageChanged(_:))
        language.setAccessibilityLabel(L.t("ax.settings.language"))
        languagePopup = language
        stack.addArrangedSubview(row(L.t("settings.language"), language))

        let hotkeyButton = NSButton(title: settings.describeHotkey(), target: self, action: #selector(recordHotkey(_:)))
        hotkeyButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        hotkeyButton.setAccessibilityLabel(L.t("ax.settings.hotkey"))
        hotkeyButton.setAccessibilityValue(settings.describeHotkey())
        hotkeyButton.setAccessibilityHelp(L.t("ax.settings.recordHelp"))
        self.hotkeyButton = hotkeyButton
        stack.addArrangedSubview(row(L.t("settings.hotkey"), hotkeyButton))

        // The same line the Windows settings window ends with, so the build can
        // be identified without opening the bundle's properties dialog.
        let versionLabel = NSTextField(labelWithString: "ClipType " + ClipTypeVersion)
        versionLabel.setAccessibilityLabel(String(format: L.t("ax.settings.version"), ClipTypeVersion))
        stack.addArrangedSubview(versionLabel)

        let save = NSButton(title: L.t("settings.save"), target: self, action: #selector(save))
        save.keyEquivalent = "\r"
        let cancel = NSButton(title: L.t("settings.cancel"), target: self, action: #selector(cancel))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [save, cancel])
        buttons.orientation = .horizontal
        buttons.spacing = 12
        stack.addArrangedSubview(buttons)

        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor)
        ])

        if L.isRTL {
            stack.userInterfaceLayoutDirection = .rightToLeft
        }

        win.contentView = content
        // Tab starts at the first field rather than wherever AppKit lands.
        win.initialFirstResponder = delay
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    func close() {
        stopRecording()
        window?.orderOut(nil)
        window = nil
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        // Applied on Save, so the window is never rebuilt underneath unsaved edits.
        pendingLanguage = sender.indexOfSelectedItem == 1 ? "AR" : "EN"
    }

    @objc private func recordHotkey(_ sender: NSButton) {
        guard monitor == nil else { stopRecording(); return }
        sender.title = L.t("settings.recording")
        sender.setAccessibilityValue(L.t("settings.recording"))
        // The title change is not announced on its own, so say it.
        Voice.announce(L.t("settings.recording"))
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            self?.capture(event)
            return nil
        }
    }

    private func stopRecording() {
        if let localMonitor = monitor {
            NSEvent.removeMonitor(localMonitor)
            monitor = nil
        }
        if let button = hotkeyButton {
            button.title = describe(pendingKeyCode, pendingModifiers)
            button.setAccessibilityValue(describe(pendingKeyCode, pendingModifiers))
        }
    }

    private func capture(_ event: NSEvent) {
        var modifiers: UInt32 = 0
        if event.modifierFlags.contains(.control) { modifiers |= UInt32(controlKey) }
        if event.modifierFlags.contains(.option) { modifiers |= UInt32(optionKey) }
        if event.modifierFlags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if event.modifierFlags.contains(.command) { modifiers |= UInt32(cmdKey) }

        // A shortcut with no modifier would swallow ordinary typing.
        guard modifiers != 0 else {
            NSSound.beep()
            return
        }
        pendingKeyCode = UInt32(event.keyCode)
        pendingModifiers = modifiers
        stopRecording()
    }

    private func describe(_ keyCode: UInt32, _ modifiers: UInt32) -> String {
        var parts = ""
        if modifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        return parts + KeyNames.name(for: keyCode)
    }

    @objc private func save() {
        let settings = Settings.shared

        var newDelay = Double(delayField?.stringValue ?? "") ?? settings.baseDelay
        var newMax = Double(maxDelayField?.stringValue ?? "") ?? settings.maxDelay
        newDelay = min(max(newDelay, 0), 2000)
        newMax = min(max(newMax, 0), 5000)
        if newMax < newDelay { newMax = newDelay }

        // Register the shortcut before anything is written: a rejected chord
        // must not leave the refused value on disk.
        let previousKeyCode = settings.hotkeyKeyCode
        let previousModifiers = settings.hotkeyModifiers
        if (pendingKeyCode != previousKeyCode || pendingModifiers != previousModifiers) {
            if !HotkeyManager.shared.register(keyCode: pendingKeyCode, modifiers: pendingModifiers) {
                _ = HotkeyManager.shared.register(keyCode: previousKeyCode, modifiers: previousModifiers)
                let alert = NSAlert()
                alert.messageText = L.t("alert.hotkeyTitle")
                alert.informativeText = L.t("alert.hotkeyBody")
                alert.addButton(withTitle: "OK")
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
                pendingKeyCode = previousKeyCode
                pendingModifiers = previousModifiers
                return
            }
            settings.hotkeyKeyCode = pendingKeyCode
            settings.hotkeyModifiers = pendingModifiers
        }

        settings.baseDelay = newDelay
        settings.maxDelay = newMax
        settings.randomTiming = randomBox?.state == .on
        settings.smartPunctuation = smartBox?.state == .on
        settings.wipeClipboard = wipeBox?.state == .on
        settings.trimWhitespace = trimBox?.state == .on
        settings.sounds = soundsBox?.state == .on
        settings.speakStatus = speakBox?.state == .on
        let languageChanged = settings.language != pendingLanguage
        settings.language = pendingLanguage
        settings.save()

        close()
        AppDelegate.shared.refreshMenus()
        if languageChanged { show() }
    }

    @objc private func cancel() {
        close()
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared = AppDelegate()

    private var statusItem: NSStatusItem?
    private var statusMenuItem: NSMenuItem?
    private var stopItem: NSMenuItem?
    private var cliMode = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Typer.shared.onStateChange = { [weak self] state in
            self?.updateStatus(state)
        }

        buildStatusItem()

        if !HotkeyManager.shared.register(keyCode: Settings.shared.hotkeyKeyCode,
                                          modifiers: Settings.shared.hotkeyModifiers) {
            // Never fail silently: a hotkey that did not register means the app
            // looks alive but does nothing.
            Log.write("Hotkey \(Settings.shared.describeHotkey()) could not be registered")
            let alert = NSAlert()
            alert.messageText = L.t("alert.hotkeyTitle")
            alert.informativeText = L.t("alert.hotkeyBody")
            alert.addButton(withTitle: "OK")
            NSSound.beep()
            alert.runModal()
            SettingsWindowController.shared.show()
        }

        HotkeyManager.shared.onPress = { [weak self] in
            if Typer.shared.isRunning {
                Typer.shared.stop()
            } else {
                self?.startTyping()
            }
        }

        if handleCommandLine() { return }
    }

    func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        // VoiceOver reads a status item from its accessibility label and value,
        // not from the glyph: without these it says "keyboard", which tells the
        // user nothing about which app it is or what state it is in.
        if let button = item.button {
            button.title = "⌨"
            button.toolTip = L.t("app.name") + " (" + L.t("status.ready") + ")"
            button.setAccessibilityLabel(L.t("ax.statusLabel"))
            button.setAccessibilityValue(L.t("status.ready"))
            button.setAccessibilityHelp(L.t("ax.statusHelp") + " " + Settings.shared.describeHotkey())
        }

        let menu = NSMenu()

        // The state is also the first thing in the menu, the way the Windows
        // tray menu shows it, so it can be read without hovering the icon.
        let statusEntry = NSMenuItem(title: String(format: L.t("ax.menuStatus"), L.t("status.ready")),
                                     action: nil,
                                     keyEquivalent: "")
        statusEntry.isEnabled = false
        menu.addItem(statusEntry)
        menu.addItem(NSMenuItem.separator())

        // Every item says what it does, and the typing item carries the
        // shortcut in its title because a menu title is what VoiceOver reads.
        // The shortcut is Latin symbols inside an Arabic sentence; LRM marks keep
        // the parentheses and the modifier order from being reordered.
        let shortcut = "\u{200E}" + Settings.shared.describeHotkey() + "\u{200E}"
        let typeItem = NSMenuItem(title: String(format: L.t("ax.typeWithShortcut"), shortcut),
                                  action: #selector(startTyping),
                                  keyEquivalent: "")
        typeItem.setAccessibilityHelp(L.t("ax.typeHelp"))
        menu.addItem(typeItem)

        let stop = NSMenuItem(title: L.t("menu.stop"), action: #selector(stopTyping), keyEquivalent: "")
        stop.isEnabled = false
        stop.setAccessibilityHelp(L.t("ax.stopHelp"))
        menu.addItem(stop)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: L.t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: L.t("menu.quit"), action: #selector(quit), keyEquivalent: "q")
        for entry in menu.items {
            entry.target = self
        }
        stopItem = stop
        statusMenuItem = statusEntry
        item.menu = menu
        statusItem = item
    }

    func refreshMenus() {
        if let item = statusItem {
            item.menu = nil
            NSStatusBar.system.removeStatusItem(item)
        }
        buildStatusItem()
    }

    private func updateStatus(_ state: String) {
        let typing = (state == "typing")
        let statusText = typing ? L.t("status.typing") : L.t("status.ready")

        // The glyph, the tooltip, the accessibility value and the menu entry
        // all move together: a sighted user sees the glyph change, a VoiceOver
        // user hears the value, and the menu reads the same words.
        if let button = statusItem?.button {
            button.title = typing ? "⌨…" : "⌨"
            button.toolTip = L.t("app.name") + " (" + statusText + ")"
            button.setAccessibilityLabel(L.t("ax.statusLabel"))
            button.setAccessibilityValue(statusText)
        }
        statusMenuItem?.title = String(format: L.t("ax.menuStatus"), statusText)
        stopItem?.isEnabled = typing

        if !typing && cliMode { NSApp.terminate(nil) }
    }

    @objc func startTyping() {
        Typer.shared.start()
    }

    @objc func stopTyping() {
        Typer.shared.stop()
    }

    @objc func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Command line

    /// Supports the flags the old command line tool took, so scripts and the
    /// README stay usable: --delay, --random, --smart, --wipe, --check, --help.
    private func handleCommandLine() -> Bool {
        let args = Array(CommandLine.arguments.dropFirst())
        guard !args.isEmpty else { return false }
        let settings = Settings.shared
        var index = 0
        var checkOnly = false

        while index < args.count {
            switch args[index] {
            case "--delay":
                if index + 1 < args.count, let value = Double(args[index + 1]) {
                    settings.baseDelay = min(max(value, 0), 2000)
                    index += 1
                }
            case "--random":
                settings.randomTiming = true
                if index + 1 < args.count, let value = Double(args[index + 1]) {
                    settings.maxDelay = min(max(value, 0), 5000)
                    index += 1
                }
            case "--smart": settings.smartPunctuation = true
            case "--wipe": settings.wipeClipboard = true
            case "--check": checkOnly = true
            case "--help", "-h":
                print("""
                Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.

                Usage: ClipType [options]
                  --delay <ms>      Base delay between keystrokes (default 50)
                  --random <ms>     Randomised timing, up to <ms> (default 150)
                  --smart           Longer pauses after . , ? ! :
                  --wipe            Clear the clipboard after typing
                  --check           Report the Accessibility permission and stop
                  --help            Show this help

                Without arguments ClipType runs as a menu bar app.
                """)
                exit(0)
            case "--version":
                print("ClipType " + ClipTypeVersion)
                print("Copyright (c) 2026 Ahmed Samy El-khouly")
                exit(0)
            default:
                print("Unknown parameter: \(args[index])")
                exit(1)
            }
            index += 1
        }

        if checkOnly {
            let trusted = Typer.ensureAccessibility(prompt: false)
            let text = NSPasteboard.general.string(forType: .string) ?? ""
            print("Accessibility permission: \(trusted ? "granted" : "missing (System Settings > Privacy & Security > Accessibility)")")
            print("Clipboard: \(text.count) characters")
            exit(trusted ? 0 : 1)
        }

        cliMode = true
        Typer.shared.start()
        return true
    }
}

// MARK: - Entry point

let application = NSApplication.shared
let appDelegate = AppDelegate.shared
application.delegate = appDelegate
application.run()

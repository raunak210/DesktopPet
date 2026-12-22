import AppKit
import Carbon
import ServiceManagement

// MARK: - Settings

extension Notification.Name {
    static let petSettingsChanged = Notification.Name("PetSettingsChanged")
}

/// User preferences, persisted in UserDefaults.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private func get<T>(_ key: String, _ fallback: T) -> T { d.object(forKey: key) as? T ?? fallback }
    private func set(_ key: String, _ value: Any) {
        d.set(value, forKey: key)
        NotificationCenter.default.post(name: .petSettingsChanged, object: nil)
    }

    /// Standing height in points before the species' sizeFactor multiplier.
    var size: Double { get { get("size", 110.0) } set { set("size", min(260, max(50, newValue))) } }
    var speed: Double { get { get("speed", 1.0) } set { set("speed", newValue) } }
    var walkOnWindows: Bool { get { get("walkOnWindows", true) } set { set("walkOnWindows", newValue) } }
    var climbWalls: Bool { get { get("climbWalls", true) } set { set("climbWalls", newValue) } }
    var sounds: Bool { get { get("sounds", true) } set { set("sounds", newValue) } }
    var bubbles: Bool { get { get("bubbles", true) } set { set("bubbles", newValue) } }
    var followCursor: Bool { get { get("followCursor", false) } set { set("followCursor", newValue) } }
    var alwaysOnTop: Bool { get { get("alwaysOnTop", true) } set { set("alwaysOnTop", newValue) } }
    var appComments: Bool { get { get("appComments", true) } set { set("appComments", newValue) } }
    var reactToCursor: Bool { get { get("reactToCursor", true) } set { set("reactToCursor", newValue) } }
    var canFly: Bool { get { get("canFly", true) } set { set("canFly", newValue) } }
}

// MARK: - Menus with closures

final class MenuAction: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }
}

extension NSMenu {
    @discardableResult
    func add(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = [], on: Bool? = nil,
             enabled: Bool = true, _ action: (() -> Void)? = nil) -> NSMenuItem {
        let item: NSMenuItem
        if let action {
            let a = MenuAction(action)
            item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: key)
            item.target = a
            item.representedObject = a // keeps the closure alive (target is weak)
        } else {
            item = NSMenuItem(title: title, action: nil, keyEquivalent: key)
        }
        item.keyEquivalentModifierMask = modifiers
        if let on { item.state = on ? .on : .off }
        item.isEnabled = enabled && action != nil
        addItem(item)
        return item
    }

    func submenu(_ title: String, build: (NSMenu) -> Void) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        build(sub)
        item.submenu = sub
        addItem(item)
    }

    func header(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }
}

// MARK: - Global hotkeys (Carbon; needs no Accessibility permission)

final class HotKeys {
    static let shared = HotKeys()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var installed = false

    func register(keyCode: Int, modifiers: Int, _ handler: @escaping () -> Void) {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                let id = hk.id
                DispatchQueue.main.async { HotKeys.shared.handlers[id]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let id = UInt32(handlers.count + 1)
        handlers[id] = handler
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: OSType(0x5045_5421), id: id),
                            GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }
}

// MARK: - Launch at login

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static func toggle() {
        do {
            if isEnabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Couldn't change Launch at Login"
            a.informativeText = "\(error.localizedDescription)\n\nTip: move DesktopPet.app into /Applications and try again."
            a.runModal()
        }
    }
}

// MARK: - Small helpers

func rnd(_ r: ClosedRange<Double>) -> Double { Double.random(in: r) }
func chance(_ p: Double) -> Bool { Double.random(in: 0..<1) < p }
func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

/// Seconds since the user last touched the mouse or keyboard (no permissions needed).
func userIdleSeconds() -> Double {
    let types: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
    return types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
}

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    func distance(to p: CGPoint) -> CGFloat { hypot(x - p.x, y - p.y) }
}

import Cocoa
import CoreGraphics

// MARK: - Global state

nonisolated(unsafe) var gEventTap: CFMachPort?
nonisolated(unsafe) var gFlippingEnabled: Bool = true

// MARK: - Event tap callback

func scrollCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout {
        if let tap = gEventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    guard type == .scrollWheel else {
        return Unmanaged.passUnretained(event)
    }

    guard gFlippingEnabled else {
        return Unmanaged.passUnretained(event)
    }

    let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous)

    if isContinuous == 0 {
        let deltaY = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let deltaX = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -deltaY)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: -deltaX)
    }

    return Unmanaged.passUnretained(event)
}

// MARK: - AppDelegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var statusLabel: NSMenuItem!
    var toggleItem: NSMenuItem!
    var loginItem: NSMenuItem!

    private let launchAgentLabel = "com.local.scroll-flipper"
    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents")
            .appendingPathComponent("\(launchAgentLabel).plist")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupEventTap()
        setupStatusBar()
    }

    // MARK: Event tap

    func setupEventTap() {
        guard let eventTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
            callback: scrollCallback,
            userInfo: nil
        ) else {
            let alert = NSAlert()
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "ScrollFlipper needs Accessibility access to intercept scroll events.\n\nPlease grant permission in System Settings, then relaunch the app."
            alert.alertStyle = .critical
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Quit")

            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                )
            }
            NSApp.terminate(nil)
            return
        }

        gEventTap = eventTap
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    // MARK: Status bar

    func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()

        statusLabel = NSMenuItem(title: "Scroll Flip: Active", action: nil, keyEquivalent: "")
        statusLabel.isEnabled = false
        menu.addItem(statusLabel)

        menu.addItem(.separator())

        toggleItem = NSMenuItem(title: "Pause", action: #selector(toggleFlipping), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = launchAgentInstalled() ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit ScrollFlipper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateStatusBarIcon()
    }

    func updateStatusBarIcon() {
        if let button = statusItem.button {
            let symbolName = gFlippingEnabled ? "computermouse.fill" : "computermouse"
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "ScrollFlipper")
            image?.isTemplate = true
            button.image = image
        }
    }

    func updateMenuState() {
        statusLabel.title = gFlippingEnabled ? "Scroll Flip: Active" : "Scroll Flip: Paused"
        toggleItem.title = gFlippingEnabled ? "Pause" : "Resume"
        updateStatusBarIcon()
    }

    // MARK: Actions

    @objc func toggleFlipping() {
        gFlippingEnabled.toggle()
        updateMenuState()
    }

    @objc func toggleLaunchAtLogin() {
        if launchAgentInstalled() {
            removeLaunchAgent()
            loginItem.state = .off
        } else {
            installLaunchAgent()
            loginItem.state = .on
        }
    }

    // MARK: LaunchAgent management

    func launchAgentInstalled() -> Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    func installLaunchAgent() {
        guard let execPath = Bundle.main.executablePath else { return }

        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": [execPath],
            "RunAtLoad": true,
            "KeepAlive": false,
        ]

        let dir = launchAgentURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let data = try? PropertyListSerialization.data(
            fromPropertyList: plist, format: .xml, options: 0
        )
        try? data?.write(to: launchAgentURL, options: .atomic)
    }

    func removeLaunchAgent() {
        try? FileManager.default.removeItem(at: launchAgentURL)
    }
}

// MARK: - Bootstrap

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

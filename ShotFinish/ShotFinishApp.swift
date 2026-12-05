import AppKit
import SwiftUI

@main
@MainActor
final class ShotFinishApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = ShotFinishApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private let capture = CaptureCoordinator()
    private let shortcut = GlobalShortcut()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var menuScreen: NSScreen?
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "ShotFinish")
        status.button?.setAccessibilityLabel("ShotFinish")
        status.button?.toolTip = "ShotFinish"

        status.menu = makeMenu()

        let mainMenu = NSMenu()
        mainMenu.addItem(withTitle: "ShotFinish", action: nil, keyEquivalent: "").submenu = makeMenu()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        mainMenu.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windowMenu
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu

        shortcut.start { [weak self] in
            self?.capture.request(on: NSScreen.underPointer)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "ShotFinish")
        menu.delegate = self
        menu.autoenablesItems = false
        menu.addItem(withTitle: "Capture Area", action: #selector(captureFromMenu), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit ShotFinish", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        return menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuScreen = menu === status.menu ? status.button?.window?.screen : NSScreen.main
        guard let captureItem = menu.items.first else { return }
        captureItem.isEnabled = !capture.isBusy
        captureItem.title = shortcut.active.map { "Capture Area    \($0.label)" } ?? "Capture Area"
    }

    @objc private func captureFromMenu() {
        capture.request(on: menuScreen ?? NSScreen.underPointer)
    }

    @objc private func displaysChanged() {
        menuScreen = nil
        capture.displayConfigurationChanged()
    }

    @objc private func showSettings() {
        if settings == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: ShortcutSettings(shortcut: shortcut)))
            window.title = "ShotFinish Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showSettings() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        shortcut.stop()
    }
}

extension NSScreen {
    static var underPointer: NSScreen? {
        let point = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(point) }
    }

    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

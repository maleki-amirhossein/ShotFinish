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

    private let capture: CaptureCoordinator
    private let exportHistory: ExportHistory
    private let shortcut = GlobalShortcut()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var menuScreen: NSScreen?
    private var launcherWindow: NSWindow?
    private var historyWindow: NSWindow?

    override init() {
        let appID = Bundle.main.bundleIdentifier ?? "local.shotfinish"
        var directory = URL.applicationSupportDirectory.appendingPathComponent(appID)
            .appendingPathComponent("Export History")
        var defaults: UserDefaults? = .standard
        #if DEBUG
        if CommandLine.arguments.contains("--ui-test-editors") {
            let suite = ProcessInfo.processInfo.environment["SHOTFINISH_TEST_SUITE"].flatMap(UUID.init(uuidString:))
            defaults = suite.flatMap { UserDefaults(suiteName: "local.shotfinish.tests." + $0.uuidString) }
            directory = URL(fileURLWithPath: "/private/tmp/ShotFinish-UI-\((suite ?? UUID()).uuidString)", isDirectory: true)
        }
        #endif
        let history = ExportHistory(defaults: defaults, directory: directory)
        exportHistory = history
        capture = CaptureCoordinator(exportHistory: history, defaults: defaults)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mark = NSImage(named: "StatusMark")
        mark?.size = NSSize(width: 24.6, height: 18)
        mark?.isTemplate = true
        status.button?.image = mark
        status.button?.setAccessibilityLabel("ShotFinish")
        status.button?.toolTip = "ShotFinish"

        status.menu = makeMenu()

        let mainMenu = NSMenu()
        mainMenu.addItem(withTitle: "ShotFinish", action: nil, keyEquivalent: "").submenu = makeMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        mainMenu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        mainMenu.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windowMenu
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu

        #if DEBUG
        // Drive the real editors without reading the display or registering a global shortcut.
        if CommandLine.arguments.contains("--ui-test-editors") {
            guard let bitmap = CGContext(data: nil, width: 800, height: 500, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            bitmap.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1))
            bitmap.fill(CGRect(x: 0, y: 0, width: 800, height: 500))
            if let image = bitmap.makeImage() {
                capture.editors.show(image)
                if CommandLine.arguments.contains("--second-editor") {
                    capture.editors.show(image)
                }
            }
            return
        }
        #endif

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
        menu.addItem(withTitle: "Export History…", action: #selector(showExportHistory), keyEquivalent: "").target = self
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

    @objc private func showExportHistory() {
        if historyWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: ExportHistoryView(history: exportHistory)))
            window.title = "Export History"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 800, height: 520))
            window.contentMinSize = NSSize(width: 690, height: 420)
            window.isReleasedWhenClosed = false
            window.center()
            historyWindow = window
        }
        exportHistory.refresh()
        NSApp.activate()
        historyWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showSettings() {
        if launcherWindow == nil {
            let launcher = CaptureLauncher(shortcut: shortcut, capture: capture) { [weak self] in
                self?.captureFromLauncher()
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: launcher))
            window.title = "ShotFinish"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            launcherWindow = window
        }
        NSApp.activate()
        launcherWindow?.makeKeyAndOrderFront(nil)
    }

    private func captureFromLauncher() {
        guard !capture.isBusy else { return }
        let screen = launcherWindow?.screen ?? NSScreen.underPointer
        launcherWindow?.orderOut(nil)
        capture.request(on: screen)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showSettings() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        capture.editors.canQuit() ? .terminateNow : .terminateCancel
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

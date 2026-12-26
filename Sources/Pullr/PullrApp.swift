import AppKit
import SwiftUI

@main
struct PullrApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private var appStore: AppStore { appDelegate.store }

    var body: some Scene {
        Window("Pullr", id: "main") {
            RootView()
                .environmentObject(appStore)
                .preferredColorScheme(.dark)
                .frame(minWidth: 920, minHeight: 580)
        }
        .defaultSize(width: 1100, height: 720)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesCommand()
            }

            CommandMenu("Downloads") {
                Button("Add from Clipboard") {
                    appStore.addFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button(appStore.isQueueRunning ? "Stop Queue" : "Start Queue") {
                    appStore.startQueue()
                }
                .keyboardShortcut(.return, modifiers: [.command])

                Divider()

                Button("Grid View") {
                    appStore.queueViewMode = .grid
                }
                .keyboardShortcut("1", modifiers: [.command])

                Button("List View") {
                    appStore.queueViewMode = .list
                }
                .keyboardShortcut("2", modifiers: [.command])
            }
        }

        Settings {
            SettingsView(isStandalone: true)
                .environmentObject(appStore)
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let store = AppStore()
    private var launched = false
    private var backgroundLaunch = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // SwiftUI's onOpenURL reopens a closed Window for every URL. Accept
        // download requests at the app level, even with no mounted views.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(receiveURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc private func receiveURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let value = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: value) else { return }
        let quick = BrowserPresetRequest(deepLink: url)?.startImmediately == true
        if !launched { backgroundLaunch = quick }
        store.addFromDeepLink(url)
        if !quick { showWindow() }
    }

    private func showWindow() {
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showWindow() }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        launched = true
        if backgroundLaunch {
            NSApp.windows.filter { $0.canBecomeMain }.forEach { $0.orderOut(nil) }
        }
    }
}

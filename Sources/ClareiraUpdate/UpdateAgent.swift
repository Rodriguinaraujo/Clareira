import AppKit
import Sparkle

// Separate, unprivileged UI process. Only the enclosing Clareira app is a valid target.
@main
@MainActor
final class UpdateAgent: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
    private var updater: SPUUpdater?

    static func main() {
        let app = NSApplication.shared
        let agent = UpdateAgent()
        app.delegate = agent
        withExtendedLifetime(agent) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let parent = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        guard let host = Bundle(url: parent), host.bundleIdentifier == "local.clareira.mac" else { exit(1) }
        let driver = SPUStandardUserDriver(hostBundle: host, delegate: nil)
        let updater = SPUUpdater(hostBundle: host, applicationBundle: host, userDriver: driver, delegate: self)
        self.updater = updater
        do { try updater.start() } catch {
            NSLog("Sparkle: %@", error.localizedDescription)
            exit(1)
        }
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates()
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }
}

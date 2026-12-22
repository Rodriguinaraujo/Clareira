import SwiftUI
import IOKit
import AVFoundation

@MainActor
final class MenuController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var item: NSStatusItem?
    private let panel = NSPopover()
    weak var updates: AppUpdates?
    let monitor = MenuMonitor()
    private var workspace: Workspace?
    private var showMain: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func configure(model: Workspace, showMain: @escaping () -> Void) {
        self.workspace = model
        self.showMain = showMain
        guard item == nil else { return }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item = status
        updateLanguage()
        status.button?.target = self
        status.button?.action = #selector(toggle)
        panel.behavior = .transient
        panel.delegate = self
        panel.animates = false
    }

    func updateLanguage() {
        item?.button?.toolTip = L("Clareira • Monitor do sistema")
        item?.button?.image = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: L("Monitor do Clareira"))
    }

    func manageFan(remove: Bool) {
        monitor.fanControl.manage(remove: remove)
    }

    @objc func toggle() {
        guard updates?.installing != true, let button = item?.button, let workspace else { return }
        if panel.isShown {
            panel.performClose(nil)
            return
        }
        let height = min(735, (button.window?.screen?.visibleFrame.height ?? 750) - 40)
        let content = MenuPanel(monitor: monitor, open: { [weak self] in
            self?.panel.performClose(nil)
            NSApp.activate(ignoringOtherApps: true)
            self?.showMain?()
        }, close: { [weak self] in self?.panel.performClose(nil) })
        .frame(width: 374, height: height)
        .environment(\.locale, AppLanguage.locale)
        panel.contentViewController = NSHostingController(rootView: content)
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if panel.isShown {
            panel.contentViewController?.view.window?.makeKey()
            monitor.start(workspace)
        }
    }

    func popoverDidClose(_ notification: Notification) { monitor.stop() }
    func applicationWillTerminate(_ notification: Notification) { monitor.fanControl.cancel(); monitor.stop() }
}

struct MenuReading: Sendable {
    let fan = FanState(ThermalSensors())
    let cpuTemperature = CoreTemperature.read()
    let status: SystemSnapshot
    let gpu: Double?
    let received: Double
    let sent: Double
    let interface: String?
    let camera = AVCaptureDevice.default(for: .video)?.isInUseByAnotherApplication
    let microphone = AVCaptureDevice.default(for: .audio)?.isInUseByAnotherApplication
    let screenOn = CGDisplayIsAsleep(CGMainDisplayID()) == 0

    init(_ status: SystemSnapshot) {
        self.status = status
        gpu = status.gpu?.compactMap(\.usage).first(where: { (0...100).contains($0) }) ?? Self.gpuUsage()
        let active = status.network?.max {
            ($0.rxRateMbs ?? 0) + ($0.txRateMbs ?? 0) < ($1.rxRateMbs ?? 0) + ($1.txRateMbs ?? 0)
        }
        interface = active?.name
        received = active?.rxRateMbs ?? 0
        sent = active?.txRateMbs ?? 0
    }

    private static func gpuUsage() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString,
                                                    kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
        guard let value = stats?["Device Utilization %"] as? Double, (0...100).contains(value) else { return nil }
        return value
    }
}

@MainActor
final class MenuMonitor: ObservableObject {
    @Published private(set) var current: MenuReading?
    @Published private(set) var samples = [MenuReading]()
    @Published private(set) var error: String?
    @Published private(set) var updated: Date?
    let fanControl = FanControl()
    @Published var byMemory = false
    private var process: Process?
    private var reader: Task<Void, Never>?

    func start(_ workspace: Workspace) {
        stop()
        samples.removeAll()
        current = nil
        updated = nil
        error = nil
        guard let installation = workspace.installation, MoleInstallation(url: installation.url) == installation else {
            error = L("Localize o Mole na janela do Clareira.")
            return
        }
        // Run the streaming collector directly so closing the popover always stops it.
        let executable = installation.url.resolvingSymlinksInPath().deletingLastPathComponent()
            .appendingPathComponent("bin/status-go")
        let worker = Process()
        let pipe = Pipe()
        worker.executableURL = executable
        worker.environment = Mole.environment(for: installation)
        worker.arguments = ["--watch", "--interval", "2s", "--proc-cpu-alerts=false"]
        worker.standardOutput = pipe
        worker.standardError = FileHandle.nullDevice
        worker.standardInput = FileHandle.nullDevice
        do {
            try worker.run()
        } catch {
            self.error = L("Coleta indisponível. Confira a instalação do Mole.")
            return
        }
        process = worker
        let initial = workspace.snapshot
        let timestamp = workspace.snapshotTime
        reader = Task { [weak self] in
            if let initial {
                let cached = await Task.detached { MenuReading(initial) }.value
                guard !Task.isCancelled, self?.process === worker else { return }
                self?.current = cached
                self?.updated = timestamp
            }
            do {
                var first = true
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard !Task.isCancelled, let self, self.process === worker else { return }
                    let snapshot = try Mole.decode(SystemSnapshot.self, from: Data(line.utf8))
                    // The first watch sample can precede hardware and disk discovery.
                    if first {
                        first = false
                        if snapshot.hardware?.model?.isEmpty != false { continue }
                    }
                    let reading = await Task.detached { MenuReading(snapshot) }.value
                    guard !Task.isCancelled, self.process === worker else { return }
                    current = reading
                    updated = .now
                    samples.append(reading)
                    if samples.count > 30 { samples.removeFirst() }
                }
            } catch {
                if worker.isRunning { worker.terminate() }
            }
            if !Task.isCancelled, self?.process === worker {
                self?.error = L("Coleta interrompida. Reabra o monitor para tentar novamente.")
            }
        }
    }

    func stop() {
        reader?.cancel()
        reader = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
    }
}

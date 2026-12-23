import Foundation

// All hardware access is serialized on the main queue, including disconnects.
final class Controller {
    private var sensor: ThermalSensors?
    private(set) var owner: UUID?
    private(set) var mode = FanMode.auto
    private var deadline = ContinuousClock.now
    private var ramp = ContinuousClock.now
    private var goal = 0.0
    private var pendingRestore = false

    private func safe() -> Bool {
        guard let cpu = CoreTemperature.read() else { return false }
        return cpu <= 80 && ProcessInfo.processInfo.thermalState == .nominal
    }

    @discardableResult
    func restore() -> Int {
        guard let sensor else { return 0 }
        pendingRestore = true
        for _ in 0..<6 {
            _ = sensor.setManual(false)
            usleep(300_000)
            if sensor.read("F0Md") == 0 {
                usleep(300_000)
                if sensor.read("F0Md") == 0 {
                    owner = nil
                    mode = .auto
                    pendingRestore = false
                    self.sensor = nil
                    return 0
                }
            }
        }
        return 2
    }

    func select(_ choice: FanMode, client: UUID) -> Int {
        guard owner == nil || owner == client else { return 1 }
        guard let device = sensor ?? ThermalSensors() else { return 1 }
        var state = FanState(device)
        if choice == .auto {
            guard owner != nil || state.supported else { return 1 }
            sensor = device
            owner = client
            return restore()
        }
        // A switch first releases manual control. Never command a speed below
        // the OS target or current speed, even when dropping from Max to Cool.
        let expiry = owner == nil ? ContinuousClock.now + .seconds(300) : deadline
        if owner != nil {
            guard restore() == 0 else { return 2 }
            for _ in 0..<20 {
                state = FanState(device)
                if state.canStart(choice, cpu: CoreTemperature.read()) { break }
                usleep(200_000)
            }
        }
        guard state.canStart(choice, cpu: CoreTemperature.read()), let maximum = state.maximum,
              safe(), ContinuousClock.now < expiry, device.read("F0Md") == 0 else { return 1 }
        sensor = device
        owner = client
        deadline = expiry
        mode = choice
        goal = choice.target(maximum: maximum)
        ramp = .now + .seconds(15)
        _ = device.setManual(true)
        _ = device.setTarget(goal)
        for _ in 0..<15 {
            usleep(100_000)
            if matches(device) { return 0 }
        }
        return restore() == 0 ? 1 : 2
    }

    private func matches(_ device: ThermalSensors) -> Bool {
        guard device.read("F0Md") == 1, let target = device.read("F0Tg") else { return false }
        return abs(target - goal) < 1
    }

    func tick() {
        guard let sensor else { return }
        guard !pendingRestore, ContinuousClock.now < deadline, safe(), matches(sensor),
              let rpm = sensor.read("F0Ac"), rpm >= 0, rpm <= 12000,
              ContinuousClock.now < ramp || rpm >= goal * 0.8 else {
            restore()
            return
        }
    }
}

final class Session: NSObject, FanProtocol {
    let id = UUID()
    let controller: Controller
    init(_ controller: Controller) { self.controller = controller }
    func select(_ mode: String, reply: @escaping (Int) -> Void) {
        guard let choice = FanMode(rawValue: mode) else { reply(1); return }
        DispatchQueue.main.sync { reply(controller.select(choice, client: id)) }
    }
    func status(reply: @escaping (String) -> Void) {
        DispatchQueue.main.sync { reply(controller.owner == id ? controller.mode.rawValue : FanMode.auto.rawValue) }
    }
    func disconnect() {
        DispatchQueue.main.async {
            if self.controller.owner == self.id { self.controller.restore() }
        }
    }
}

@main
final class FanHelper: NSObject, NSXPCListenerDelegate {
    private let controller = Controller()
    private let uid: uid_t
    private let initial: String
    private let service = NSXPCListener(machServiceName: FanIPC.name)

    init(uid: uid_t, initial: String) {
        self.uid = uid
        self.initial = initial
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == uid else { return false }
        if listener === service {
            connection.exportedInterface = NSXPCInterface(with: FanBrokerProtocol.self)
            connection.exportedObject = FanBroker(initial: initial, delegate: self)
            connection.resume()
            return true
        }
        let session = Session(controller)
        connection.exportedInterface = NSXPCInterface(with: FanProtocol.self)
        connection.exportedObject = session
        connection.invalidationHandler = { session.disconnect() }
        connection.interruptionHandler = { session.disconnect() }
        connection.resume()
        return true
    }

    static func main() {
        let args = CommandLine.arguments
        guard geteuid() == 0, args.count == 4, let uid = uid_t(args[1]), uid > 0,
              FanTrust.validHash(args[2]), args[3] == FanTrust.policy else { exit(1) }
        let delegate = FanHelper(uid: uid, initial: args[2])
        let listener = delegate.service
        listener.setConnectionCodeSigningRequirement("identifier \"local.clareira.mac\"")
        listener.delegate = delegate
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { delegate.controller.tick() }
        timer.resume()
        signal(SIGTERM, SIG_IGN)
        let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termination.setEventHandler { exit(Int32(delegate.controller.restore())) }
        termination.resume()
        listener.resume()
        withExtendedLifetime((listener, delegate, timer, termination)) { dispatchMain() }
    }
}

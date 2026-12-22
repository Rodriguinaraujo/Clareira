import Foundation
import IOKit

// AppleSMC user client, 80-byte parameter block. Read only.
final class ThermalSensors {
    private var connection: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(connection) }

    private func query(_ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: 80)
        var size = output.count
        let result = IOConnectCallStructMethod(connection, 2, input, input.count, &output, &size)
        guard result == KERN_SUCCESS, size == 80, output[40] == 0 else { return nil }
        return output
    }

    func read(_ key: String) -> Double? {
        var input = [UInt8](repeating: 0, count: 80)
        input[0..<4] = ArraySlice(key.utf8.reversed())
        input[42] = 9
        guard let info = query(input), (1...32).contains(info[28]) else { return nil }
        input[28] = info[28]
        input[42] = 5
        guard let data = query(input) else { return nil }
        switch String(decoding: info[32..<36].reversed(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)) {
        case "flt" where info[28] == 4:
            let value = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 48, as: Float.self) }
            return value.isFinite ? Double(value) : nil
        case "ui8": return Double(data[48])
        case "fpe2": return Double(Int(data[48]) * 256 + Int(data[49])) / 4
        case "sp78": return Double(Int8(bitPattern: data[48])) + Double(data[49]) / 256
        default: return nil
        }
    }
}

// Resolve the optional HID temperature interfaces at runtime.
enum CoreTemperature {
    static func read() -> Double? {
        typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        typealias Match = @convention(c) (CFTypeRef, CFDictionary) -> Int32
        typealias Services = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
        typealias Property = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
        typealias Event = @convention(c) (CFTypeRef, Int32, Int64, Int32) -> Unmanaged<CFTypeRef>?
        typealias Value = @convention(c) (CFTypeRef, Int32) -> Double
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        defer { dlclose(library) }
        func resolve<T>(_ name: String, _ type: T.Type) -> T? {
            dlsym(library, name).map { unsafeBitCast($0, to: type) }
        }
        guard let create = resolve("IOHIDEventSystemClientCreate", Create.self),
              let match = resolve("IOHIDEventSystemClientSetMatching", Match.self),
              let services = resolve("IOHIDEventSystemClientCopyServices", Services.self),
              let property = resolve("IOHIDServiceClientCopyProperty", Property.self),
              let event = resolve("IOHIDServiceClientCopyEvent", Event.self),
              let value = resolve("IOHIDEventGetFloatValue", Value.self),
              let client = create(nil)?.takeRetainedValue() else { return nil }
        _ = match(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        guard let devices = services(client)?.takeRetainedValue() as? [AnyObject] else { return nil }
        let readings = devices.compactMap { device -> Double? in
            guard let name = property(device, "Product" as CFString)?.takeRetainedValue() as? String,
                  name.hasPrefix("pACC") || name.hasPrefix("eACC"),
                  let sample = event(device, 15, 0, 0)?.takeRetainedValue() else { return nil }
            let degrees = value(sample, 15 << 16)
            return (1...125).contains(degrees) ? degrees : nil
        }
        return readings.max()
    }
}

enum FanMode: String, CaseIterable, Sendable {
    case auto = "Auto", cool = "Resfriar", max = "Máx"

    func target(maximum: Double) -> Double {
        self == .cool ? (maximum * 0.7).rounded() : maximum
    }
}

struct FanState: Sendable {
    let rpm: Double?
    let maximum: Double?
    let minimum: Double?
    let mode: Double?
    let target: Double?
    let supported: Bool

    init(_ sensor: ThermalSensors?) {
        rpm = sensor?.read("F0Ac").flatMap { (0...12000).contains($0) ? $0 : nil }
        maximum = sensor?.read("F0Mx")
        minimum = sensor?.read("F0Mn")
        mode = sensor?.read("F0Md")
        target = sensor?.read("F0Tg")
        var model = [CChar](repeating: 0, count: 64)
        var size = model.count
        supported = sysctlbyname("hw.model", &model, &size, nil, 0) == 0 &&
            String(decoding: model.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self) == "MacBookPro17,1" &&
            sensor?.read("FNum") == 1 && (mode == 0 || mode == 1)
    }

    func canStart(_ choice: FanMode, cpu: Double?) -> Bool {
        guard supported else { return false }
        if choice == .auto { return true }
        guard mode == 0, let rpm, let maximum, let minimum, let target, let cpu,
              (1...80).contains(cpu), (1000...9000).contains(maximum),
              minimum > 0, minimum < maximum, target >= 0 else { return false }
        return choice.target(maximum: maximum) >= max(minimum, rpm, target)
    }
}

#if FAN_HELPER
extension ThermalSensors {
    func setManual(_ on: Bool) -> Bool {
        write(key: "F0Md", bytes: [on ? 1 : 0], type: "ui8 ")
    }

    func setTarget(_ rpm: Double) -> Bool {
        write(key: "F0Tg", bytes: withUnsafeBytes(of: Float(rpm)) { Array($0) }, type: "flt ")
    }

    private func write(key: String, bytes: [UInt8], type: String) -> Bool {
        var input = [UInt8](repeating: 0, count: 80)
        input[0..<4] = ArraySlice(key.utf8.reversed())
        input[42] = 9
        guard let info = query(input), info[28] == bytes.count,
              info[32..<36].reversed().elementsEqual(type.utf8) else { return false }
        input[28..<37] = info[28..<37]
        input[42] = 6
        input[48..<(48 + bytes.count)] = ArraySlice(bytes)
        return query(input) != nil
    }
}
#endif

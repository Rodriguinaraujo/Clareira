import Foundation

enum FanIPC {
    static let name = "local.clareira.mac.fan"
    static let executable = "/Library/PrivilegedHelperTools/" + name
    static let plist = "/Library/LaunchDaemons/" + name + ".plist"
}

@objc(ClareiraFanProtocol)
protocol FanProtocol {
    func select(_ mode: String, reply: @escaping (Int) -> Void)
    func status(reply: @escaping (String) -> Void)
}

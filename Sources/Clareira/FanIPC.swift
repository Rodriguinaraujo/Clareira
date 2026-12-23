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

// This interface can only request a channel. It exposes no hardware operations.
@objc(ClareiraFanBroker)
protocol FanBrokerProtocol {
    func connect(_ client: String, signature: Data, reply: @escaping (NSXPCListenerEndpoint?) -> Void)
}

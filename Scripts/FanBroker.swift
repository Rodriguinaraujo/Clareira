import Foundation

// One private listener per bootstrap connection. The ticket is public and
// replayable: XPC must also match the live sender's CDHash on every message.
final class FanBroker: NSObject, FanBrokerProtocol {
    private let initial: String
    private let delegate: NSXPCListenerDelegate
    private var listener: NSXPCListener?

    init(initial: String, delegate: NSXPCListenerDelegate) {
        self.initial = initial
        self.delegate = delegate
    }

    func connect(_ client: String, signature: Data, reply: @escaping (NSXPCListenerEndpoint?) -> Void) {
        guard listener == nil,
              let requirement = FanTrust.requirement(client: client, initial: initial, signature: signature)
        else { reply(nil); return }
        let channel = NSXPCListener.anonymous()
        channel.setConnectionCodeSigningRequirement(requirement)
        channel.delegate = delegate
        listener = channel
        channel.resume()
        reply(channel.endpoint)
    }

    deinit { listener?.invalidate() }
}

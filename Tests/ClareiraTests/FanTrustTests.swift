import Foundation
import Security

// No hardware or privileged service. The system still enforces the real
// sender's code requirement on the anonymous XPC connection.
final class Probe: NSObject, NSXPCListenerDelegate, FanProtocol {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: FanProtocol.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }
    func status(reply: @escaping (String) -> Void) { reply("ok") }
    func select(_ mode: String, reply: @escaping (Int) -> Void) { fatalError() }
}

final class Bootstrap: NSObject, NSXPCListenerDelegate {
    let initial: String
    init(initial: String) { self.initial = initial }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: FanBrokerProtocol.self)
        connection.exportedObject = FanBroker(initial: initial, delegate: Probe())
        connection.resume()
        return true
    }
}

@main
struct FanTrustTests {
    static func check(client: String, initial: String, proof: Data, allowed: Bool) {
        let delegate = Bootstrap(initial: initial)
        let service = NSXPCListener.anonymous()
        service.delegate = delegate
        service.setConnectionCodeSigningRequirement("identifier \"local.clareira.fan-tests\"")
        service.resume()
        let session = NSXPCConnection(listenerEndpoint: service.endpoint)
        session.remoteObjectInterface = NSXPCInterface(with: FanBrokerProtocol.self)
        let requirement = "cdhash H\"\(CommandLine.arguments[1])\""
        session.setCodeSigningRequirement(requirement)
        session.resume()
        defer {
            session.invalidate()
            service.invalidate()
            withExtendedLifetime(delegate) {}
        }
        let broker = session.synchronousRemoteObjectProxyWithErrorHandler { error in
            fatalError("Broker error: \(error)")
        } as! FanBrokerProtocol
        let done = DispatchSemaphore(value: 0)
        broker.connect(client, signature: proof) { endpoint in
            guard let endpoint else { fatalError("Expected a valid signed identity") }
            let channel = NSXPCConnection(listenerEndpoint: endpoint)
            channel.setCodeSigningRequirement(requirement)
            channel.remoteObjectInterface = NSXPCInterface(with: FanProtocol.self)
            channel.resume()
            let remote = channel.remoteObjectProxyWithErrorHandler { _ in
                precondition(!allowed, "Valid client denied")
                done.signal()
            } as! FanProtocol
            remote.status { value in
                precondition(allowed && value == "ok", "Unexpected client accepted")
                done.signal()
            }
            precondition(done.wait(timeout: .now() + 5) == .success)
            channel.invalidate()
        }
    }

    static func main() throws {
        let client = CommandLine.arguments[1]
        let old = String(repeating: "a", count: 40)
        let proof = try FanTrust.testKey.signature(for: FanTrust.message(client))
        precondition(FanTrust.verify(proof, client: client))
        precondition(!FanTrust.verify(proof, client: old))
        precondition(!FanTrust.verify(proof.dropLast(), client: client))
        var changed = proof
        changed[0] ^= 1
        precondition(FanTrust.requirement(client: client, initial: old, signature: changed) == nil)
        precondition(FanTrust.requirement(client: client, initial: old, signature: Data()) == nil)
        precondition(FanTrust.requirement(client: "", initial: "", signature: Data()) == nil)
        check(client: client, initial: client, proof: Data(), allowed: true)
        check(client: client, initial: old, proof: proof, allowed: true)
        let copied = try FanTrust.testKey.signature(for: FanTrust.message(old))
        check(client: old, initial: client, proof: copied, allowed: false)
        print("Ventoinha • autorização inicial, atualização assinada, adulteração e identidade XPC verificadas")
    }
}

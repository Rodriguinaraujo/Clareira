import Foundation

enum FanTicket {
    static func load(client: String, initial: String) async -> Data? {
        guard FanTrust.validHash(client), FanTrust.validHash(initial) else { return nil }
        if client == initial { return Data() }
        let key = "ClareiraFanSignature"
        if let cached = UserDefaults.standard.data(forKey: key), FanTrust.verify(cached, client: client) {
            return cached
        }
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              GitHubRelease.components(version) != nil,
              let url = URL(string: "https://github.com/Rodriguinaraujo/Clareira/releases/download/v\(version)/ClareiraFan.sig")
        else { return nil }
        do {
            let request = URLRequest(url: url, timeoutInterval: 12)
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 128 else { return nil }
                data.append(byte)
            }
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let signature = Data(base64Encoded: text), FanTrust.verify(signature, client: client) else { return nil }
            UserDefaults.standard.set(signature, forKey: key)
            return signature
        } catch { return nil }
    }
}

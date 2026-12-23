import Foundation

// Generate and check the exact message understood by the installed helper.
@main
struct FanSignature {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, FanTrust.validHash(args[1]) else { exit(1) }
        let client = args[1]
        if args[2] == "--message" {
            FileHandle.standardOutput.write(FanTrust.message(client))
        } else {
            let text = try String(contentsOfFile: args[2], encoding: .utf8)
            guard let signature = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  FanTrust.verify(signature, client: client) else { exit(1) }
        }
    }
}

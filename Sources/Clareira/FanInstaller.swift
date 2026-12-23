import Foundation
import Security

enum FanInstaller {
    static func hash(_ code: SecStaticCode) -> String? {
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, [], &info) == errSecSuccess,
              let bytes = (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data,
              bytes.count == 20 else { return nil }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static var client: String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var snapshot: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &snapshot) == errSecSuccess, let snapshot else { return nil }
        return hash(snapshot)
    }

    static var helper: String? {
        Bundle.main.object(forInfoDictionaryKey: "ClareiraFanHash") as? String
    }

    static var installed: Bool { initialClient != nil }

    static var initialClient: String? {
        guard let helper, FanTrust.validHash(helper),
              let data = try? Data(contentsOf: URL(fileURLWithPath: FanIPC.plist)),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = plist["ProgramArguments"] as? [String], args.count == 4,
              args[0] == FanIPC.executable, args[1] == String(getuid()),
              FanTrust.validHash(args[2]), args[3] == FanTrust.policy else { return nil }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: FanIPC.executable) as CFURL, [], &code) == errSecSuccess,
              let code, hash(code) == helper else { return nil }
        return args[2]
    }

    // Only invoked by the install/remove actions. No runtime command goes through a shell.
    static func manage(remove: Bool) -> Bool {
        guard let client, FanTrust.validHash(client), let helper, FanTrust.validHash(helper),
              let binary = Bundle.main.url(forAuxiliaryExecutable: "ClareiraFan") else { return false }
        let definition: [String: Any] = [
            "Label": FanIPC.name, "ProgramArguments": [FanIPC.executable, String(getuid()), client, FanTrust.policy],
            "MachServices": [FanIPC.name: true], "ExitTimeOut": 15
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: definition, format: .xml, options: 0),
              let xml = String(data: data, encoding: .utf8) else { return false }
        let script = #"""
        on run argv
            set cmd to "/bin/sh -c " & quoted form of (item 1 of argv) & " clareira"
            repeat with i from 2 to 4
                set cmd to cmd & " " & quoted form of (item i of argv)
            end repeat
            do shell script cmd with administrator privileges with prompt (item 5 of argv)
        end run
        """#
        let prepare = #"""
        set -eu
        umask 077
        tmp=$(/usr/bin/mktemp -d /private/var/root/clareira.XXXXXXXX)
        trap '/bin/rm -f "$tmp/helper" "$tmp/job"; /bin/rmdir "$tmp"' EXIT
        /bin/cp -X "$1" "$tmp/helper"
        /usr/sbin/chown root:wheel "$tmp/helper"
        /bin/chmod 755 "$tmp/helper"
        /usr/bin/codesign --verify --strict -R="cdhash H\"$2\"" "$tmp/helper"
        /usr/bin/printf '%s' "$3" > "$tmp/job"
        /usr/bin/plutil -lint "$tmp/job"
        """#
        let stop = """
        set -eu
        if /bin/launchctl print system/\(FanIPC.name) >/dev/null 2>&1; then
            /bin/launchctl bootout system/\(FanIPC.name)
        fi
        """
        let finish = remove ? """
        /bin/rm -f \(FanIPC.plist) \(FanIPC.executable)
        """ : """
        /usr/bin/install -o root -g wheel -m 755 "$tmp/helper" \(FanIPC.executable)
        /usr/bin/install -o root -g wheel -m 644 "$tmp/job" \(FanIPC.plist)
        /bin/launchctl bootstrap system \(FanIPC.plist)
        """
        let worker = Process()
        worker.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        worker.arguments = ["-e", script, [remove ? "" : prepare, stop, finish].joined(separator: "\n"), binary.path, helper, xml,
                            L("Clareira precisa de autorização para gerenciar o serviço da ventoinha.")]
        worker.standardOutput = FileHandle.nullDevice
        do { try worker.run() } catch { return false }
        worker.waitUntilExit()
        return worker.terminationStatus == 0 && (remove ? !FileManager.default.fileExists(atPath: FanIPC.plist) : initialClient == client)
    }
}

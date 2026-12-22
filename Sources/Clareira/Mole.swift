import Foundation

struct MoleInstallation: Equatable, Sendable {
    let url: URL
    private let target: URL
    private let modified: Date?
    private let fileNumber: UInt64?

    init?(url: URL) {
        guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        let target = url.resolvingSymlinksInPath()
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: target.path),
              attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        self.url = url
        self.target = target
        modified = attributes[.modificationDate] as? Date
        fileNumber = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    static let preference = "MoleExecutable"
    static var directories: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let defaults = ["/opt/homebrew/bin", "/usr/local/bin", home.appendingPathComponent("homebrew/bin").path]
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        return defaults + paths.filter { $0.hasPrefix("/") }
    }

    static func detect() -> MoleInstallation? {
        if let path = UserDefaults.standard.string(forKey: preference), path.hasPrefix("/"),
           let saved = MoleInstallation(url: URL(fileURLWithPath: path)) { return saved }
        for directory in directories {
            for name in ["mo", "mole"] {
                let url = URL(fileURLWithPath: directory).appendingPathComponent(name)
                if let candidate = MoleInstallation(url: url), candidate.hasComponents { return candidate }
            }
        }
        return nil
    }

    var hasComponents: Bool {
        let root = target.deletingLastPathComponent()
        return ["bin/status-go", "bin/analyze-go", "bin/clean.sh", "bin/installer.sh", "bin/uninstall.sh", "bin/optimize.sh"]
            .allSatisfy { FileManager.default.isReadableFile(atPath: root.appendingPathComponent($0).path) }
    }

    static func version(in output: String) -> String? {
        for line in output.split(separator: "\n") {
            let fields = line.split(whereSeparator: { $0.isWhitespace })
            if fields.count >= 3, fields[0] == "Mole", fields[1] == "version",
               fields[2].first?.isNumber == true { return String(fields[2]) }
        }
        return nil
    }

    static func brew(for current: MoleInstallation?) -> URL? {
        var bins = directories
        if let current { bins.insert(current.url.deletingLastPathComponent().path, at: 0) }
        for path in bins {
            let bin = URL(fileURLWithPath: path)
            let brew = bin.appendingPathComponent("brew")
            guard FileManager.default.isExecutableFile(atPath: brew.path) else { continue }
            if let current {
                let cellar = bin.deletingLastPathComponent().appendingPathComponent("Cellar/mole").resolvingSymlinksInPath()
                guard current.target.path.hasPrefix(cellar.path + "/") else { continue }
            }
            return brew
        }
        return nil
    }
}

struct MoleResult: Sendable {
    let stdout: Data
    let stderr: String

}

enum MoleError: LocalizedError {
    case installationChanged
    case commandFailed(Int32)
    case unexpectedPreview

    var errorDescription: String? {
        switch self {
        case .installationChanged:
            "A instalação do Mole mudou. Localize o executável novamente e gere uma nova prévia antes de limpar."
        case let .commandFailed(code):
            "O Mole encerrou a operação (código \(code)). Verifique as permissões de acesso e tente novamente."
        case .unexpectedPreview:
            "A resposta do Mole não confirmou uma prévia concluída. A limpeza permanece indisponível."
        }
    }
}

enum Mole {
    static func execute(_ installation: MoleInstallation, _ arguments: [String]) async throws -> MoleResult {
        try await run(installation, executable: installation.url, arguments: arguments)
    }

    // Load only the discovery functions. Keep NUL delimiters so names and paths
    // never depend on the truncated text displayed by Mole's interactive menu.
    static func installerPaths(_ installation: MoleInstallation, folder: URL?) async throws -> Data {
        let script = #"""
        set -euo pipefail
        module=$1
        folder=$2
        set -- --dry-run
        export MOLE_TEST_MODE=1 MOLE_DRY_RUN=1
        source "$module" > /dev/null
        trap cleanup_temp_files EXIT
        if [[ -n "$folder" ]]; then
            [[ -d "$folder" && -r "$folder" && -x "$folder" ]] || exit 4
            export MOLE_INSTALLER_SCAN_MAX_DEPTH=64
            scan_installers_in_path "$folder"
        else
            scan_all_installers
        fi
        """#
        let root = installation.url.resolvingSymlinksInPath().deletingLastPathComponent()
        let module = root.appendingPathComponent("bin/installer.sh")
        let args = ["-c", script, "Clareira", module.path, folder?.path ?? ""]
        return try await run(installation, executable: URL(fileURLWithPath: "/bin/bash"), arguments: args).stdout
    }

    static func optimize(_ installation: MoleInstallation, task: Optimization, preview: Bool) async throws -> OptimizationResult {
        let root = installation.url.resolvingSymlinksInPath().deletingLastPathComponent()
        let args = ["-c", optimizationScript, "Clareira", root.path, task.rawValue, preview ? "preview" : "apply"]
        let result = try await run(installation, executable: URL(fileURLWithPath: "/bin/bash"), arguments: args)
        let lines = String(decoding: result.stdout, as: UTF8.self).split(separator: "\n")
        guard let last = lines.last, last.hasPrefix("CLAREIRA:"), let outcome = OptimizationResult(
            rawValue: String(last.dropFirst("CLAREIRA:".count))
        ) else { throw MoleError.unexpectedPreview }
        return outcome
    }

    // Use the installed dispatcher directly. The CLI entry point runs the entire catalog.
    // Installation path and action are positional arguments, never shell source.
    private static let optimizationScript = #"""
    set -euo pipefail
    [[ "$EUID" -ne 0 && $# -eq 3 ]] || exit 2
    export LC_ALL=C LANG=C MOLE_OPTIMIZE_SUDO_AVAILABLE=false
    SCRIPT_DIR=$1
    requested=$2
    case "$3" in
        preview) export MOLE_DRY_RUN=1 ;;
        apply) export MOLE_DRY_RUN=0 ;;
        *) exit 2 ;;
    esac
    source "$SCRIPT_DIR/lib/core/common.sh"
    trap cleanup_temp_files EXIT
    source "$SCRIPT_DIR/lib/core/sudo.sh"
    source "$SCRIPT_DIR/lib/optimize/diagnostics.sh"
    source "$SCRIPT_DIR/lib/optimize/maintenance.sh"
    source "$SCRIPT_DIR/lib/optimize/tasks.sh"
    source "$SCRIPT_DIR/lib/manage/whitelist.sh"
    load_whitelist optimize
    optimize_outcomes_reset
    execute_optimization "$requested"
    [[ "${#MOLE_OPTIMIZE_RESULT_ACTIONS[@]}" == 1 && "${MOLE_OPTIMIZE_RESULT_ACTIONS[0]}" == "$requested" ]] || exit 3
    printf '\nCLAREIRA:%s\n' "${MOLE_OPTIMIZE_RESULT_OUTCOMES[0]}"
    """#

    private static func run(_ installation: MoleInstallation, executable: URL,
                            arguments: [String]) async throws -> MoleResult {
        try await Task.detached(priority: .userInitiated) {
            guard MoleInstallation(url: installation.url) == installation else {
                throw MoleError.installationChanged
            }

            let files = FileManager.default
            let directory = files.temporaryDirectory.appendingPathComponent("Clareira-\(UUID())")
            try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            defer { try? files.removeItem(at: directory) }

            // Separate files let the CLI write both streams without pipe backpressure.
            let outputURL = directory.appendingPathComponent("stdout")
            let errorURL = directory.appendingPathComponent("stderr")
            try Data().write(to: outputURL)
            try Data().write(to: errorURL)
            let output = try FileHandle(forWritingTo: outputURL)
            let errors = try FileHandle(forWritingTo: errorURL)
            defer {
                try? output.close()
                try? errors.close()
            }

            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.currentDirectoryURL = files.homeDirectoryForCurrentUser
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = errors

            process.environment = environment(for: installation)

            try process.run()
            process.waitUntilExit()

            let result = try MoleResult(
                stdout: Data(contentsOf: outputURL),
                stderr: plainText(String(decoding: Data(contentsOf: errorURL), as: UTF8.self))
            )
            guard process.terminationReason == .exit, process.terminationStatus == 0 else {
                throw MoleError.commandFailed(process.terminationStatus)
            }
            return result
        }.value
    }

    static func environment(for installation: MoleInstallation) -> [String: String] {
        let inherited = ProcessInfo.processInfo.environment
        // Keep the user's home and temp paths. Avoid shell startup hooks and
        // inherited Mole flags that can change the meaning of a command.
        var environment = inherited.filter {
            ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE", "PATH"].contains($0.key)
        }
        environment["HOME"] = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [installation.url.deletingLastPathComponent().path,
                     "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        let inheritedPaths = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        environment["PATH"] = (paths + inheritedPaths.filter { $0.hasPrefix("/") }).joined(separator: ":")
        environment["TERM"] = "dumb"
        environment["NO_COLOR"] = "1"
        return environment
    }

    static func decode<Model: Decodable>(_ type: Model.Type, from data: Data) throws -> Model {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }

    static func plainText(_ output: String) -> String {
        output.replacingOccurrences(of: "\u{001B}\\[[0-?]*[ -/]*[@-~]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct SystemSnapshot: Decodable, Sendable {
    struct GPU: Decodable {
        let usage: Double?
        let coreCount: Int?
    }

    struct Network: Decodable {
        let name: String
        let rxRateMbs: Double?
        let txRateMbs: Double?
    }

    struct Thermal: Decodable {
        let cpuTemp: Double?
        let gpuTemp: Double?
        let batteryTemp: Double?
        let fanSpeed: Double?
        let fanCount: Int?
        let systemPower: Double?
    }

    struct Battery: Decodable {
        let percent: Double?
        let capacity: Double?
        let status: String?
        let cycleCount: Int?
    }

    struct AppProcess: Decodable, Identifiable {
        let pid: Int
        let name: String
        let cpu: Double?
        let memoryBytes: Int64?
        var id: Int { pid }
    }

    let gpu: [GPU]?
    let network: [Network]?
    let thermal: Thermal?
    let batteries: [Battery]?
    let topProcesses: [AppProcess]?
    let processStale: Bool?
    let healthScoreMsg: String?

    struct Hardware: Decodable {
        let model: String?
        let cpuModel: String?
        let osVersion: String?
    }

    struct CPU: Decodable {
        let usage: Double?
        let logicalCpu: Int?
        let load1: Double?
    }

    struct Memory: Decodable {
        let used: Int64?
        let total: Int64?
        let usedPercent: Double?
    }

    struct Disk: Decodable {
        let mount: String?
        let used: Int64?
        let total: Int64?
        let usedPercent: Double?
    }

    let host: String?
    let hardware: Hardware?
    let healthScore: Int?
    let uptime: String?
    let cpu: CPU?
    let memory: Memory?
    let disks: [Disk]?
}

struct DiskScan: Decodable, Sendable {
    struct Entry: Decodable, Identifiable, Sendable {
        let name: String
        let path: String
        let size: Int64
        let isDir: Bool
        let scanStatus: String?

        var id: String { path }
        var url: URL { URL(fileURLWithPath: path, isDirectory: isDir) }
        var measuredSize: String { scanSize(size, status: scanStatus) }
    }

    let path: String
    let entries: [Entry]?
    let totalSize: Int64
    let totalFiles: Int?
    let scanStatus: String?
}

func scanSize(_ bytes: Int64, status: String?) -> String {
    switch status {
    case "unavailable": "Indisponível"
    case "partial": "\(displayBytes(bytes))+"
    default: displayBytes(bytes)
    }
}

func displayBytes(_ bytes: Int64) -> String {
    if bytes == 0 { return "0 B" }
    return bytes.formatted(.byteCount(style: .file, spellsOutZero: false).locale(Locale(identifier: "pt_BR")))
}

func displayPercent(_ percent: Double?) -> String {
    guard let percent else { return "—" }
    return (percent / 100).formatted(.percent.precision(.fractionLength(0...1)).locale(Locale(identifier: "pt_BR")))
}

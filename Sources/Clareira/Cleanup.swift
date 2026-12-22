import Foundation

enum Category: String, CaseIterable, Identifiable, Sendable {
    case apps = "Caches de aplicativos"
    case logs = "Registros e diagnósticos"
    case browsers = "Navegadores"
    case development = "Desenvolvimento"
    case cloud = "Nuvem e escritório"
    case system = "Caches do macOS"

    var id: Self { self }
    var icon: String {
        switch self {
        case .apps: "square.stack.3d.up.fill"
        case .logs: "doc.text.fill"
        case .browsers: "globe"
        case .development: "chevron.left.forwardslash.chevron.right"
        case .cloud: "icloud.fill"
        case .system: "gearshape.fill"
        }
    }

    static func classify(_ path: String, section: String) -> Category? {
        if path.hasPrefix("Library/Logs/") { return .logs }
        if path.hasPrefix(".npm/_logs/") || path.hasPrefix(".cache/pip/") { return .development }
        if path.hasPrefix("Library/Application Support/Google/GoogleUpdater/crx_cache/") { return .browsers }
        guard path.hasPrefix("Library/Caches/") else { return nil }
        switch section {
        case "Browsers": return .browsers
        case "Developer tools": return .development
        case "Cloud & Office": return .cloud
        case "User essentials", "System": return .system
        default: return .apps
        }
    }
}

struct FileStamp: Equatable, Sendable {
    let directory: Bool
    let device: UInt64
    let inode: UInt64
    let modified: Date
    let size: UInt64

    init?(_ url: URL) {
        guard url.resolvingSymlinksInPath().path == url.path,
              let info = try? FileManager.default.attributesOfItem(atPath: url.path),
              let type = info[.type] as? FileAttributeType,
              type == .typeRegular || type == .typeDirectory,
              let device = info[.systemNumber] as? NSNumber,
              let inode = info[.systemFileNumber] as? NSNumber,
              let modified = info[.modificationDate] as? Date,
              let size = info[.size] as? NSNumber else { return nil }
        directory = type == .typeDirectory
        self.device = device.uint64Value
        self.inode = inode.uint64Value
        self.modified = modified
        self.size = size.uint64Value
    }

    func moveToTrash(_ url: URL) -> Bool {
        guard FileStamp(url) == self else { return false }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            return true
        } catch { return false }
    }
}

struct Candidate: Identifiable, Sendable {
    let url: URL
    let category: Category
    let bytes: Int64
    private let stamp: FileStamp
    var id: String { url.path }

    init?(path: String, section: String, bytes: Int64, home: URL) {
        let prefix = home.path + "/"
        guard path.hasPrefix(prefix),
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
                .contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              let category = Category.classify(String(path.dropFirst(prefix.count)), section: section)
        else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let stamp = FileStamp(url) else { return nil }
        self.url = url
        self.category = category
        self.stamp = stamp
        self.bytes = bytes
    }

    func moveToTrash() -> Bool {
        stamp.moveToTrash(url)
    }
}

struct CleanupPreview: Sendable {
    let items: [Candidate]
    let skipped: Int
    let created = Date()

    static func generate(_ installation: MoleInstallation) async throws -> Self {
        let started = Date()
        let result = try await Mole.execute(installation, ["clean", "--dry-run"])
        let output = Mole.plainText(String(decoding: result.stdout, as: UTF8.self))
        guard let heading = output.range(of: "\nDry run complete - no changes made\n", options: .backwards)
        else { throw MoleError.unexpectedPreview }
        let summary = output[heading.upperBound...].split(separator: "\n")
        if summary.first?.hasPrefix("No significant reclaimable space") == true ||
            summary.first?.hasPrefix("No additional reclaimable space") == true {
            return Self(items: [], skipped: 0)
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let file = home.appendingPathComponent(".config/mole/clean-list.txt")
        guard summary.first?.hasPrefix("Potential space: ") == true,
              summary.contains(Substring("Detailed file list: " + file.path)),
              file.resolvingSymlinksInPath().path == file.path,
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let modified = attributes[.modificationDate] as? Date, modified >= started,
              let report = try? String(contentsOf: file, encoding: .utf8),
              report.hasPrefix("# Mole Cleanup Preview - "), report.contains("\n# Summary\n")
        else { throw MoleError.unexpectedPreview }
        return try parse(report, home: home)
    }

    static func parse(_ report: String, home: URL) throws -> Self {
        var section = ""
        var candidates = [Candidate]()
        var skipped = 0
        let units = ["B", "KB", "MB", "GB", "TB"]
        for line in report.components(separatedBy: "\n") {
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("=== "), line.hasSuffix(" ==="), line.count > 8 {
                section = String(line.dropFirst(4).dropLast(4))
                continue
            }
            let parts = line.components(separatedBy: "  # ")
            guard parts.count == 2, !section.isEmpty else { throw MoleError.unexpectedPreview }
            // Mole also lists descendants already included in a measured parent.
            if parts[1].contains(", counted under ") { continue }
            let size = parts[1].prefix { $0 != "," }
            let number = size.prefix { $0.isNumber || $0 == "." }
            guard let value = Double(number), value >= 0, value < 1_000_000,
                  let exponent = units.firstIndex(of: String(size.dropFirst(number.count))),
                  let item = Candidate(path: parts[0], section: section,
                                       bytes: Int64(value * pow(1024, Double(exponent))), home: home)
            else {
                skipped += 1
                continue
            }
            candidates.append(item)
        }
        var paths = Set<String>()
        let items = candidates.sorted { $0.id.count < $1.id.count }.filter { item in
            var parent = item.url.deletingLastPathComponent()
            while parent.path != "/" {
                if paths.contains(parent.path) { return false }
                parent.deleteLastPathComponent()
            }
            return paths.insert(item.id).inserted
        }
        return Self(items: items.sorted { $0.bytes > $1.bytes }, skipped: skipped)
    }
}

struct CleanupReport {
    var moved = 0
    var bytes: Int64 = 0
    var failed = [String]()
}

extension Collection where Element == Candidate {
    var totalBytes: Int64 { reduce(0) { $0 + $1.bytes } }
    var countLabel: String { count == 1 ? "1 item" : L("%@ itens", count) }
}

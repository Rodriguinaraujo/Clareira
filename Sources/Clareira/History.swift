import Foundation

struct HistoryItem: Codable, Sendable {
    let path: String
    let bytes: Int64?
    let trashed: Bool
    var partial = false
}

struct Cleaning: Identifiable, Sendable {
    let id: String
    let date: Date
    let title: String
    var daily = false
    var items = [HistoryItem]()
    var reportedSize: String?
    var incomplete = false

    // Translate the operation only. Preserve user-provided app names in old journals.
    var displayTitle: String {
        guard let separator = title.range(of: " · ") else { return L(title) }
        return L(String(title[..<separator.lowerBound])) + title[separator.lowerBound...]
    }

    var trashSize: String {
        let moved = items.filter(\.trashed)
        let size = moved.reduce(Int64(0)) { $0 + ($1.bytes ?? 0) }
        if moved.contains(where: { $0.partial || $0.bytes == nil }) {
            return size == 0 ? L("Indisponível") : displayBytes(size) + "+"
        }
        return displayBytes(size)
    }

    var freed: String {
        let removed = items.filter { !$0.trashed }
        if removed.isEmpty { return "0 B" }
        if let reportedSize, removed.count == items.count { return reportedSize }
        guard removed.allSatisfy({ $0.bytes != nil }) else { return L("Indisponível") }
        return displayBytes(removed.reduce(0) { $0 + ($1.bytes ?? 0) })
    }

    var dateText: String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale)
        return date.formatted(daily ? style : style.hour().minute().second())
    }
}

// Persist each successful move immediately. An interrupted batch retains its
// completed entries, and concurrent operations use separate journals.
struct CleaningJournal: Sendable {
    struct Record: Codable {
        let title: String
        let date: Date
        let item: HistoryItem
    }

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Clareira/History")
    }

    let title: String
    let file: URL
    let date = Date()

    init(_ title: String, directory: URL = Self.directory) {
        self.title = title
        file = directory.appendingPathComponent(UUID().uuidString + ".jsonl")
    }

    func append(_ item: HistoryItem) async throws {
        let files = FileManager.default
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        var data = try JSONEncoder().encode(Record(title: title, date: date, item: item))
        data.append(10)
        if !files.fileExists(atPath: file.path) {
            try data.write(to: file, options: .withoutOverwriting)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } else {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        }
    }
}

struct HistoryData: Sendable {
    var sessions = [Cleaning]()
    var partial = false

    static func load(directory: URL = CleaningJournal.directory,
                     log: URL = FileManager.default.homeDirectoryForCurrentUser
                        .appendingPathComponent("Library/Logs/mole/operations.log")) async -> Self {
        var data = Self()
        let manager = FileManager.default
        if manager.fileExists(atPath: directory.path) {
            do {
                let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                for url in urls where url.pathExtension == "jsonl" {
                    guard let contents = try? Data(contentsOf: url) else { data.partial = true; continue }
                    var session: Cleaning?
                    for line in contents.split(separator: 10) {
                        guard let record = try? JSONDecoder().decode(CleaningJournal.Record.self, from: line) else {
                            data.partial = true
                            continue
                        }
                        if session == nil {
                            session = Cleaning(id: url.lastPathComponent, date: record.date, title: record.title)
                        }
                        session?.items.append(record.item)
                    }
                    if let session { data.sessions.append(session) }
                }
            } catch { data.partial = true }
        }
        if manager.fileExists(atPath: log.path) {
            if let raw = try? Data(contentsOf: log) {
                data.importMole(String(decoding: raw, as: UTF8.self))
            } else { data.partial = true }
        }
        data.sessions.sort { $0.date > $1.date }
        return data
    }

    mutating func importMole(_ log: String) {
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let iso = ISO8601DateFormatter()
        let commands = ["clean": "Limpeza", "purge": "Projetos", "installer": "Instaladores",
                        "uninstall": "Desinstalação", "analyze": "Análise de disco"]
        var runs = [String: Cleaning]()
        let start = #/^# =+ (\w+) run=([^ ]+) session started at (.{19}) =+$/#
        let end = #/^# =+ (\w+) run=([^ ]+) session ended at .{19}, \d+ items?, ([0-9.]+)([KMGT]?B) =+$/#
        let operation = #/^\[.{19}\] \[(\w+) run=([^ ]+)\] (REMOVED|TRASHED) (.+)$/#
        let suffix = #/ \((?:batch|[0-9.]+[KMGT]?B)\)$/#
        for line in log.split(separator: "\n") {
            if let match = line.wholeMatch(of: start), let name = commands[String(match.1)],
               let date = local.date(from: String(match.3)) {
                let key = "\(match.1)/\(match.2)"
                runs[key] = Cleaning(id: key, date: date, title: name + " · Mole", incomplete: true)
            } else if let match = line.wholeMatch(of: operation) {
                let key = "\(match.1)/\(match.2)"
                let path = String(match.4.replacing(suffix, with: ""))
                runs[key]?.items.append(HistoryItem(path: path, bytes: nil, trashed: match.3 == "TRASHED"))
            } else if let match = line.wholeMatch(of: end) {
                let key = "\(match.1)/\(match.2)"
                runs[key]?.reportedSize = match.3.replacing(".", with: AppLanguage.locale.decimalSeparator ?? ".") + " " + match.4
                runs[key]?.incomplete = false
            } else if line.contains("\t") {
                // Older TSV records carry no session identifier.
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 7, let name = commands[String(fields[1])],
                      ["DELETED", "TRASHED"].contains(fields[2]), let date = iso.date(from: String(fields[0])),
                      let bytes = Int64(fields[6]), bytes >= 0 else { continue }
                let day = Calendar.current.startOfDay(for: date)
                let key = "day/\(fields[1])/\(day.timeIntervalSince1970)"
                if runs[key] == nil {
                    runs[key] = Cleaning(id: key, date: day, title: name + " · Mole", daily: true)
                }
                runs[key]?.items.append(HistoryItem(path: String(fields[3]), bytes: bytes, trashed: fields[2] == "TRASHED"))
            }
        }
        sessions += runs.values.filter { !$0.items.isEmpty }
    }
}

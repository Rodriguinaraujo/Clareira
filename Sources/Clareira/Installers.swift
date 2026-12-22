import AppKit

struct Installer: Identifiable, Sendable {
    let url: URL
    let stamp: FileStamp
    var id: String { url.path }
    var size: Int64 { Int64(stamp.size) }
    var date: String {
        stamp.modified.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()
            .locale(AppLanguage.locale))
    }

    init?(_ path: String, within folder: URL?) {
        guard path.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: false).standardizedFileURL
        if let folder, folder.path != "/", !url.path.hasPrefix(folder.path + "/") { return nil }
        guard ["dmg", "pkg", "mpkg", "iso", "xip", "zip"].contains(url.pathExtension.lowercased()),
              !url.pathComponents.contains(".Trash"), !url.pathComponents.contains(".Trashes"),
              !url.pathComponents.dropLast().contains(where: { $0.lowercased().hasSuffix(".app") }),
              let stamp = FileStamp(url), !stamp.directory else { return nil }
        self.url = url
        self.stamp = stamp
    }
}

enum InstallerAge: Int, CaseIterable {
    case month = 30, quarter = 90, all = 0
    var label: String {
        switch self {
        case .month: L("30 dias ou mais")
        case .quarter: L("90 dias ou mais")
        case .all: L("Todas as datas")
        }
    }
}

struct InstallerScan: Sendable {
    let files: [Installer]
    let skipped: Int

    static func collect(_ installation: MoleInstallation, folder: URL?) async throws -> Self {
        let output = try await Mole.installerPaths(installation, folder: folder)
        var unique = [String: Installer]()
        var skipped = 0
        for bytes in output.split(separator: 0) {
            guard let path = String(bytes: bytes, encoding: .utf8),
                  let file = Installer(path, within: folder) else {
                skipped += 1
                continue
            }
            unique[file.id] = file
        }
        let files = unique.values.sorted {
            if $0.stamp.modified == $1.stamp.modified { return $0.id < $1.id }
            return $0.stamp.modified < $1.stamp.modified
        }
        return Self(files: files, skipped: skipped)
    }
}

@MainActor
final class Installers: ObservableObject {
    @Published private(set) var files: [Installer] = []
    @Published private(set) var folder: URL?
    @Published private(set) var scanned = false
    @Published private(set) var searching = false
    @Published private(set) var moving = false
    @Published private(set) var message: String?
    @Published private(set) var skipped = 0
    @Published var age = InstallerAge.month {
        didSet { selected.removeAll() }
    }
    @Published var selected = Set<String>()
    @Published var confirming = false
    private var scanDate = Date()
    var visible: [Installer] {
        guard age != .all, let cutoff = Calendar.current.date(byAdding: .day, value: -age.rawValue, to: scanDate)
        else { return files }
        return files.filter { $0.stamp.modified <= cutoff }
    }
    var selection: [Installer] { visible.filter { selected.contains($0.id) } }

    func chooseFolder(_ installation: MoleInstallation) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = L("Buscar instaladores")
        panel.directoryURL = folder ?? FileManager.default.homeDirectoryForCurrentUser
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await scan(installation, in: url.standardizedFileURL.resolvingSymlinksInPath()) }
    }

    func scan(_ installation: MoleInstallation, in folder: URL?) async {
        guard !searching, !moving else { return }
        self.folder = folder
        searching = true
        scanned = false
        message = nil
        files = []
        selected.removeAll()
        skipped = 0
        defer { searching = false }
        do {
            let result = try await InstallerScan.collect(installation, folder: folder)
            files = result.files
            skipped = result.skipped
            scanDate = .now
            scanned = true
        } catch {
            message = L("A busca foi interrompida. Confira as permissões e a instalação do Mole ou escolha uma pasta menor.")
        }
    }

    func moveSelection(_ workspace: Workspace) async {
        let chosen = selection
        guard !workspace.working, !moving, !searching, !chosen.isEmpty else { return }
        moving = true
        let journal = CleaningJournal("Instaladores")
        var moved = Set<String>()
        var failed = [String]()
        var bytes: Int64 = 0
        for (index, item) in chosen.enumerated() {
            message = L("Movendo item %@ de %@…", index + 1, chosen.count)
            if await Task.detached(priority: .userInitiated, operation: { item.stamp.moveToTrash(item.url) }).value {
                await workspace.record(journal, url: item.url, bytes: item.size)
                moved.insert(item.id)
                bytes += item.size
            } else {
                failed.append(item.id)
            }
        }
        files.removeAll { moved.contains($0.id) }
        selected.removeAll()
        if !moved.isEmpty { workspace.invalidateFileViews() }
        var result = L("Na Lixeira • %@ de %@ • %@", moved.count, chosen.count, displayBytes(bytes))
        if !failed.isEmpty {
            result += L("\nItens alterados ou inacessíveis. Atualize a busca antes de tentar novamente.\n") + failed.joined(separator: "\n")
        }
        message = result
        moving = false
    }
}

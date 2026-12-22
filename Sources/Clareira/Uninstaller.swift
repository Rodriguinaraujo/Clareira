import AppKit

struct InstalledApp: Decodable, Identifiable, Sendable {
    let name: String
    let path: String
    let bundleId: String
    let source: String
    var id: String { path }
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }

    static func identifier(at url: URL) -> String? {
        guard url.pathExtension == "app",
              let plist = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let identifier = plist["CFBundleIdentifier"] as? String,
              identifier.range(of: #"^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)+$"#, options: .regularExpression) != nil
        else { return nil }
        return identifier
    }

    var eligible: Bool {
        let normalized = bundleId.lowercased()
        return !normalized.hasPrefix("com.apple.") && normalized != Bundle.main.bundleIdentifier?.lowercased()
            && !path.hasPrefix("/System/") && !path.hasPrefix("/Volumes/")
            && !path.contains(".app/") && !url.pathComponents.contains(".Trash")
            && url.standardizedFileURL.path == path && Self.identifier(at: url) == bundleId
    }
}

struct AppItem: Identifiable, Sendable {
    let url: URL
    let stamp: FileStamp
    let title: String
    let bytes: Int64
    let partial: Bool
    let isApp: Bool
    var id: String { url.path }

    init?(_ url: URL, title: String, isApp: Bool = false) {
        guard let stamp = FileStamp(url), !isApp || stamp.directory else { return nil }
        self.url = url
        self.stamp = stamp
        self.title = title
        self.isApp = isApp
        var size: Int64 = 0
        var incomplete = false
        if stamp.directory {
            let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
            if let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys),
                                                           errorHandler: { _, _ in incomplete = true; return true }) {
                for case let child as URL in walker {
                    guard let info = try? child.resourceValues(forKeys: keys) else {
                        incomplete = true
                        continue
                    }
                    if info.isRegularFile == true { size += Int64(info.fileSize ?? 0) }
                }
            } else { incomplete = true }
        } else { size = Int64(stamp.size) }
        bytes = size
        partial = incomplete
    }
}

struct AppReview: Sendable {
    let app: InstalledApp
    let items: [AppItem]
    let shared: Bool
    let inaccessible: Bool

    static func inspect(_ app: InstalledApp, shared: Bool, library: URL) async -> Self? {
        guard app.eligible, let package = AppItem(app.url, title: "Aplicativo", isApp: true) else { return nil }
        var items = [package]
        var inaccessible = false
        if !shared {
            let id = app.bundleId
            let locations = [
                ("Caches", id, "Cache"),
                ("Logs", id, "Registros"),
                ("Preferences", id + ".plist", "Preferências"),
                ("Saved Application State", id + ".savedState", "Estado salvo"),
                ("HTTPStorages", id, "Armazenamento da internet"),
                ("HTTPStorages", id + ".binarycookies", "Cookies"),
                ("Cookies", id + ".binarycookies", "Cookies"),
                ("WebKit", id, "Dados de navegação"),
                ("Application Scripts", id, "Scripts do aplicativo"),
                ("Application Support", id, "Dados do aplicativo"),
                ("Containers", id, "Contêiner e dados pessoais")
            ]
            for (directory, filename, title) in locations {
                let url = library.appendingPathComponent(directory).appendingPathComponent(filename)
                do {
                    _ = try FileManager.default.attributesOfItem(atPath: url.path)
                    if let item = AppItem(url, title: title) { items.append(item) }
                    else { inaccessible = true }
                } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                    continue
                } catch { inaccessible = true }
            }
        }
        return Self(app: app, items: items, shared: shared, inaccessible: inaccessible)
    }
}

@MainActor
final class Uninstaller: ObservableObject {
    @Published var apps: [InstalledApp] = []
    @Published var search = ""
    @Published var review: AppReview?
    @Published var selected = Set<String>()
    @Published var confirmation = false
    @Published var progress: String?
    @Published var message: String?
    @Published var loadedFrom: MoleInstallation?
    @Published private(set) var removing = false

    var selection: [AppItem] { review?.items.filter { selected.contains($0.id) } ?? [] }
    var filtered: [InstalledApp] {
        apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
            || $0.bundleId.localizedCaseInsensitiveContains(search) }
    }

    func load(_ installation: MoleInstallation) async {
        guard progress == nil else { return }
        progress = L("Consultando os aplicativos instalados…")
        message = nil
        defer { progress = nil }
        do {
            let output = try await Mole.execute(installation, ["uninstall", "--list"])
            apps = try await Task.detached {
                let list = try Mole.decode([InstalledApp].self, from: output.stdout)
                return list.filter(\.eligible).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }.value
            loadedFrom = installation
        } catch {
            message = L("Não foi possível consultar o Mole. Tente atualizar a lista ou escolha um aplicativo no Finder.")
        }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Revisar")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = InstalledApp.identifier(at: url) else {
            message = L("Escolha um aplicativo com identificador válido.")
            return
        }
        let app = apps.first { $0.path == url.path } ?? InstalledApp(
            name: url.deletingPathExtension().lastPathComponent, path: url.standardizedFileURL.path,
            bundleId: id, source: "App")
        Task { await inspect(app) }
    }

    func inspect(_ app: InstalledApp) async {
        guard progress == nil else { return }
        message = nil
        selected.removeAll()
        progress = L("Localizando arquivos de %@…", app.name)
        defer { progress = nil }
        let shared = apps.contains { $0.bundleId == app.bundleId && $0.path != app.path }
            || NSWorkspace.shared.urlsForApplications(withBundleIdentifier: app.bundleId).contains {
                $0.standardizedFileURL.path != app.path && !$0.pathComponents.contains(".Trash")
                    && FileManager.default.fileExists(atPath: $0.path)
            }
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        review = await AppReview.inspect(app, shared: shared, library: library)
        if review == nil { message = L("Aplicativo protegido, alterado ou inacessível. Escolha outro aplicativo.") }
    }

    func remove(from workspace: Workspace) async {
        guard let review, progress == nil, !workspace.working else { return }
        let chosen = selection
        guard !chosen.isEmpty, let appItem = review.items.first else { return }
        let app = review.app
        guard NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleId).isEmpty else {
            message = L("Encerre %@ antes de mover os itens.", app.name)
            return
        }
        guard app.eligible, FileStamp(app.url) == appItem.stamp else {
            message = L("O aplicativo mudou. Volte à lista e faça uma nova revisão.")
            return
        }
        removing = true
        defer { removing = false }
        let journal = CleaningJournal("Desinstalador · \(app.name)")
        var moved = [AppItem]()
        var failed = [String]()
        // The package is first. If it cannot be moved, preserve its data.
        for item in chosen {
            progress = L("Movendo item %@ de %@…", moved.count + failed.count + 1, chosen.count)
            let success = await Task.detached { item.stamp.moveToTrash(item.url) }.value
            if success {
                await workspace.record(journal, url: item.url, bytes: item.bytes, partial: item.partial)
                moved.append(item)
            } else {
                failed.append(item.id)
                if item.isApp { break }
            }
        }
        if moved.contains(where: \.isApp) { apps.removeAll { $0.path == app.path } }
        if !moved.isEmpty { workspace.invalidateFileViews() }
        let total = moved.reduce(Int64(0)) { $0 + $1.bytes }
        let measured = scanSize(total, status: moved.contains(where: \.partial) ? "partial" : nil)
        message = L("%@ • %@ de %@ na Lixeira • %@", app.name, moved.count, chosen.count, measured)
        if !failed.isEmpty {
            message = (message ?? "") + L("\nVerifique as permissões ou alterações nos caminhos abaixo.\n") + failed.joined(separator: "\n")
            if !moved.contains(where: \.isApp) {
                let remaining = review.items.filter { item in !moved.contains { $0.id == item.id } }
                self.review = AppReview(app: app, items: remaining, shared: review.shared, inaccessible: review.inaccessible)
                selected.removeAll()
                progress = nil
                return
            }
        }
        selected.removeAll()
        self.review = nil
        progress = nil
    }
}

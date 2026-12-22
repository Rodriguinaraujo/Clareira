import AppKit
import SwiftUI

@main
struct ClareiraApp: App {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.automatic
    @StateObject private var updates = AppUpdates()
    @AppStorage(AppUpdates.preference) private var automatic = true
    @StateObject private var model = Workspace()
    @NSApplicationDelegateAdaptor(MenuController.self) private var menu
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Clareira", id: "main") {
            WorkspaceView(model: model, updates: updates, fan: menu.monitor.fanControl, language: $language)
                .frame(minWidth: 910, minHeight: 620)
                .onChange(of: language) { _, _ in menu.updateLanguage() }
                .onAppear {
                    if !updates.started { updates.scheduleChecks(automatic) }
                    menu.updates = updates
                    menu.configure(model: model) { openWindow(id: "main") }
                }
        }
        .onChange(of: automatic) { _, enabled in updates.scheduleChecks(enabled) }
        .defaultSize(width: 1060, height: 730)
        .commands {
            CommandGroup(after: .windowArrangement) {
                Button(L("Instalar ou reparar controle da ventoinha…")) { menu.manageFan(remove: false) }
                    .disabled(updates.installing)
                Button(L("Remover controle da ventoinha…")) { menu.manageFan(remove: true) }
                    .disabled(updates.installing)
                Divider()
                Button(L("Mostrar monitor do Clareira")) { menu.toggle() }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }
    }
}

@MainActor
final class Workspace: ObservableObject {
    @Published var section = Section.overview
    @Published var confirmingCleanup = false
    @Published private(set) var installation = MoleInstallation.detect()
    @Published var moleVersion: String?
    @Published var checkingMole = false
    @Published var updatingMole = false
    @Published var updateNotice = ""
    @Published var checkError = ""
    @Published var checkedAt: Date?
    @Published var confirmBrew = false
    @Published var setupOffer: SetupOffer?
    private var firstRun = FirstRun()

    func offerSetup() {
        guard checkedAt != nil, !working, setupOffer == nil, !confirmBrew else { return }
        setupOffer = firstRun.offer(hasMole: installation != nil, brew: MoleInstallation.brew(for: installation))
    }
    @Published private(set) var snapshot: SystemSnapshot?
    @Published private(set) var snapshotTime: Date?
    @Published private(set) var snapshotWarning = ""
    @Published private(set) var refreshing = false
    @Published private(set) var statusError: String?

    @Published private(set) var back = [URL]()
    @Published private(set) var forward = [URL]()
    @Published private(set) var scan: DiskScan?
    @Published var largest: LargestFiles?
    @Published var showingLargest = false
    @Published var pendingTrash: TrashRequest?
    @Published var diskNotice: String?
    @Published private(set) var moving = false
    @Published private(set) var folder: URL?
    @Published private(set) var scanning = false
    @Published private(set) var diskError: String?

    enum CleanupState {
        case idle
        case previewing
        case ready(CleanupPreview)
        case cleaning(Int, Int)
        case finished(CleanupReport)
        case failed(String)

        var busy: Bool {
            switch self {
            case .previewing, .cleaning: true
            default: false
            }
        }
    }
    @Published private(set) var cleanup = CleanupState.idle

    @Published var historyError = false

    func record(_ journal: CleaningJournal, url: URL, bytes: Int64, partial: Bool = false) async {
        do {
            try await journal.append(HistoryItem(path: url.path, bytes: bytes, trashed: true, partial: partial))
        } catch { historyError = true }
    }

    var working: Bool { updatingMole || checkingMole || refreshing || moving || scanning || cleanup.busy }

    func invalidateFileViews() {
        scan = nil
        largest = nil
        diskNotice = nil
        cleanup = .idle
        selected.removeAll()
    }

    func locateMole() {
        guard !working else { return }
        let panel = NSOpenPanel()
        panel.message = L("Escolha o arquivo mo na pasta bin da sua instalação do Homebrew.")
        panel.prompt = L("Usar executável")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if let bin = installation?.url.deletingLastPathComponent() { panel.directoryURL = bin }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard ["mo", "mole"].contains(url.lastPathComponent),
              let executable = MoleInstallation(url: url), executable.hasComponents else {
            checkError = L("Escolha mo ou mole de uma instalação completa do Mole.")
            statusError = checkError
            return
        }
        UserDefaults.standard.set(url.path, forKey: MoleInstallation.preference)
        Task { await checkMole(force: true) }
    }

    func checkMole(force: Bool = false) async {
        guard !working else { return }
        let found = MoleInstallation.detect()
        guard force || checkedAt == nil || found != installation else { return }
        checkingMole = true
        defer { checkingMole = false; checkedAt = .now }
        if found != installation {
            invalidateFileViews()
            diskError = nil
            snapshot = nil
            snapshotTime = nil
            statusError = nil
            installation = found
        }
        checkError = ""
        moleVersion = nil
        guard let found else { return }
        do {
            let result = try await Mole.execute(found, ["--version"])
            guard found.hasComponents, let version = MoleInstallation.version(in: Mole.plainText(String(decoding: result.stdout, as: UTF8.self))) else {
                checkError = L("O Mole não informou uma versão válida ou faltam componentes.")
                return
            }
            moleVersion = version
        } catch { checkError = L("Não foi possível verificar a instalação do Mole.") }
    }

    func refresh() async {
        guard !refreshing, !updatingMole, let installation else { return }
        refreshing = true
        statusError = nil
        defer { refreshing = false }

        do {
            let result = try await Mole.execute(installation, ["status", "--json"])
            snapshot = try Mole.decode(SystemSnapshot.self, from: result.stdout)
            snapshotTime = .now
            snapshotWarning = result.stderr
        } catch {
            statusError = L("Verifique o executável do Mole e tente atualizar novamente.")
        }
    }

    func chooseFolder() {
        guard !scanning else { return }
        let panel = NSOpenPanel()
        panel.prompt = L("Analisar")
        panel.message = L("Escolha uma pasta ou volume para medir o uso do disco.")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = folder ?? FileManager.default.homeDirectoryForCurrentUser
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await analyze(url) }
    }

    enum Direction { case visit, previous, next, reload }

    func analyze(_ destination: URL, direction: Direction = .visit) async {
        guard !scanning, !moving, let installation else { return }
        let url = destination.standardizedFileURL.resolvingSymlinksInPath()
        if let folder, folder.path != url.path {
            switch direction {
            case .previous:
                guard back.last == destination else { return }
                back.removeLast()
                forward.append(folder)
            case .next:
                guard forward.last == destination else { return }
                forward.removeLast()
                back.append(folder)
            case .visit:
                back.append(folder)
                forward.removeAll()
            case .reload: return
            }
        }
        scanning = true
        folder = url
        scan = nil
        largest = nil
        pendingTrash = nil
        if direction != .reload {
            showingLargest = false
            diskNotice = nil
        }
        diskError = nil
        defer { scanning = false }
        do {
            let result = try await Mole.execute(installation, ["analyze", "--json", url.path])
            scan = try await Task.detached {
                let raw = try Mole.decode(DiskScan.self, from: result.stdout)
                let sorted = raw.entries?.sorted { $0.size > $1.size }
                return DiskScan(path: raw.path, entries: sorted, totalSize: raw.totalSize,
                                totalFiles: raw.totalFiles, scanStatus: raw.scanStatus)
            }.value
        } catch {
            diskError = L("Verifique se o Clareira tem acesso à pasta e tente novamente.")
        }
    }

    func requestTrash(_ entry: DiskScan.Entry) {
        guard let folder, let request = TrashRequest(entry: entry, folder: folder) else {
            diskNotice = L("Item inacessível ou alterado. Atualize a análise e tente novamente.")
            return
        }
        pendingTrash = request
    }

    func trash(_ request: TrashRequest) async {
        guard !moving, !scanning, !cleanup.busy, let folder, folder == request.folder,
              scan != nil else { return }
        moving = true
        let moved = await Task.detached { request.stamp.moveToTrash(request.entry.url) }.value
        if moved {
            await record(CleaningJournal("Análise de disco"), url: request.entry.url,
                         bytes: request.entry.size, partial: request.entry.scanStatus != "complete")
        }
        moving = false
        if moved {
            diskNotice = L("Item enviado à Lixeira • ") + request.entry.name
            if case .ready = cleanup {
                cleanup = .idle
                selected.removeAll()
            }
            await analyze(folder, direction: .reload)
        } else {
            diskNotice = L("Não foi possível mover o item. Verifique se houve alterações e se você tem permissão.")
        }
    }

    @Published var selected = Set<String>()
    @Published var expanded = Set<Category>()

    var selection: [Candidate] {
        guard case let .ready(preview) = cleanup else { return [] }
        return preview.items.filter { selected.contains($0.id) }
    }

    func preview() async {
        guard !moving, !cleanup.busy, let installation else { return }
        selected.removeAll()
        expanded.removeAll()
        cleanup = .previewing
        do {
            cleanup = .ready(try await CleanupPreview.generate(installation))
        } catch {
            cleanup = .failed(L("Verifique as permissões do Mole e gere uma nova prévia."))
        }
    }

    func clean() async {
        guard !moving, !scanning, case let .ready(preview) = cleanup else { return }
        let items = selection
        guard !items.isEmpty else { return }
        guard Date().timeIntervalSince(preview.created) < 600 else {
            cleanup = .failed(L("A prévia expirou após 10 minutos. Gere uma nova para revisar os itens atuais."))
            return
        }
        cleanup = .cleaning(0, items.count)
        selected.removeAll()
        let journal = CleaningJournal("Limpeza")
        var report = CleanupReport()
        for (index, item) in items.enumerated() {
            if await Task.detached(priority: .userInitiated, operation: { item.moveToTrash() }).value {
                await record(journal, url: item.url, bytes: item.bytes)
                report.moved += 1
                report.bytes += item.bytes
            } else {
                report.failed.append(item.id)
            }
            cleanup = .cleaning(index + 1, items.count)
        }
        cleanup = .finished(report)
        scan = nil
        largest = nil
        await refresh()
    }
}

enum Section: String, CaseIterable, Identifiable {
    case overview = "Visão geral"
    case disk = "Análise de disco"
    case cleanup = "Limpeza"
    case uninstall = "Desinstalador"
    case optimization = "Otimização"
    case installers = "Instaladores"
    case history = "Histórico"
    case updates = "Atualizações"

    var id: Self { self }

    var icon: String {
        switch self {
        case .overview: "gauge.with.dots.needle.50percent"
        case .disk: "internaldrive"
        case .cleanup: "sparkles"
        case .uninstall: "square.grid.2x2"
        case .optimization: "slider.horizontal.3"
        case .installers: "shippingbox"
        case .history: "clock.arrow.circlepath"
        case .updates: "arrow.down.circle"
        }
    }
}

struct WorkspaceView: View {
    @ObservedObject var model: Workspace
    @ObservedObject var updates: AppUpdates
    @ObservedObject var fan: FanControl
    @Binding var language: AppLanguage
    @StateObject private var installers = Installers()
    @StateObject private var optimizer = Optimizer()
    @StateObject private var uninstaller = Uninstaller()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        HStack(spacing: 0) {
            sidebar.disabled(model.updatingMole || uninstaller.removing || optimizer.running != nil || installers.moving)
            Divider()
            Group {
                switch model.section {
                case .overview: OverviewView(model: model)
                case .disk: DiskView(model: model)
                case .cleanup: CleanupView(model: model)
                case .history: HistoryView(workspace: model)
                case .updates: UpdatesView(model: model, updates: updates, blocked: uninstaller.progress != nil || installers.searching)
                case .installers: InstallersView(workspace: model, tool: installers)
                case .optimization: OptimizationView(workspace: model, optimizer: optimizer)
                case .uninstall: UninstallView(workspace: model, tool: uninstaller)
                }
            }
            .id(language)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .disabled(updates.installing)
        .onAppear {
            updates.busy = { [model, fan, installers, optimizer, uninstaller] in
                model.updatingMole || model.moving || model.cleanup.busy ||
                installers.moving || optimizer.running != nil || uninstaller.removing ||
                fan.busy || fan.manual
            }
        }
        .alert(L("O Clareira precisa do Mole"), isPresented: Binding(
            get: { model.setupOffer != nil },
            set: { if !$0 { model.setupOffer = nil } }
        ), presenting: model.setupOffer) { offer in
            if let brew = offer.brew {
                Button(L("Instalar Mole")) {
                    model.section = .updates
                    Task { await model.runBrew(approvedInstall: brew) }
                }
            } else {
                Button(L("Obter Homebrew")) {
                    model.section = .updates
                    NSWorkspace.shared.open(AppLanguage.homebrewURL)
                }
            }
            Button(L("Localizar Mole…")) {
                model.section = .updates
                Task { model.locateMole() }
            }
            Button(L("Agora não"), role: .cancel) {}
        } message: { offer in
            if let brew = offer.brew {
                Text(L("O Mole fornece a análise e a limpeza do Mac. Quer instalá-lo agora? O Homebrew baixará o Mole e as dependências necessárias.\n\n%@ install mole", brew.path))
            } else {
                Text(L("O Mole e o Homebrew não foram encontrados. Instale o Homebrew pelo site oficial e volte ao Clareira para instalar o Mole. Se já tem o Mole, localize o executável."))
            }
        }
        .alert(L("Histórico incompleto"), isPresented: $model.historyError) {
            Button("OK") {}
        } message: {
            Text(L("Um item foi enviado à Lixeira, mas o Clareira não conseguiu salvar o registro."))
        }
        .tint(Palette.teal)
        .environment(\.locale, AppLanguage.locale)
        .task(id: phase == .active ? model.section : nil) {
            guard phase == .active else { return }
            if uninstaller.progress == nil && !installers.searching && !installers.moving && !uninstaller.removing && optimizer.running == nil {
                await model.checkMole()
                if !Task.isCancelled { model.offerSetup() }
            }
            guard model.section == .overview else { return }
            await model.refresh()
            while phase == .active && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                await model.refresh()
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 39, height: 39)
                    .background(Palette.forest.gradient, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                Text("Clareira")
                    .font(.system(size: 21, weight: .semibold))
            }

            VStack(spacing: 5) {
                ForEach(Section.allCases) { item in
                    Button {
                        model.section = item
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: item.icon)
                                .frame(width: 20)
                                .foregroundStyle(model.section == item ? Palette.teal : Color.secondary)
                            Text(L(item.rawValue))
                                .lineLimit(1).minimumScaleFactor(0.9)
                                .font(.system(size: 13, weight: model.section == item ? .semibold : .medium))
                            Spacer(minLength: 0)
                            if item == .updates, let version = updates.available {
                                Circle().fill(Palette.teal).frame(width: 8, height: 8)
                                    .help(L("Clareira %@ disponível", version))
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 39)
                        .background(model.section == item ? Palette.teal.opacity(0.13) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.section == item ? .isSelected : [])
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Picker(selection: $language) {
                    ForEach(AppLanguage.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                } label: {
                    Label(L("Idioma"), systemImage: "globe").labelStyle(.iconOnly)
                }
                .pickerStyle(.menu)
                .id(language)
                .help(L("Idioma"))
                .padding(.bottom, 3)
                Label(model.installation == nil ? L("Mole não encontrado") : (model.checkError.isEmpty ? model.moleVersion.map { "Mole " + $0 } ?? L("Verificando Mole…") : L("Verifique o Mole")),
                      systemImage: model.moleVersion == nil ? "circle.dashed" : "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.moleVersion == nil ? Color.secondary : Palette.teal)
                    .help(model.installation?.url.path ?? L("Instale com brew install mole ou localize o executável."))
                Button(L("Localizar Mole…"), action: model.locateMole)
                    .font(.caption)
                    .disabled(model.working || uninstaller.progress != nil || installers.searching)
            }
        }
        .padding(18)
        .frame(width: 202)
        .background(.regularMaterial)
    }
}

enum Palette {
    static let forest = Color(red: 0.04, green: 0.39, blue: 0.32)
    static let teal = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.35, green: 0.87, blue: 0.71, alpha: 1)
            : NSColor(srgbRed: 0.03, green: 0.44, blue: 0.36, alpha: 1)
    })
    static let amber = Color(nsColor: .systemOrange)
    static let panel = Color(nsColor: .controlBackgroundColor)
}

struct Page<Actions: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                HStack(alignment: .center, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.system(size: 29, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(subtitle)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 10)
                    actions()
                }
                content()
            }
            .padding(28)
            .frame(maxWidth: 1160)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.top)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(19)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 15))
            .overlay {
                RoundedRectangle(cornerRadius: 15)
                    .strokeBorder(Color.primary.opacity(0.09))
                    .allowsHitTesting(false)
            }
    }
}

struct MessagePanel: View {
    let title: String
    let detail: String
    let icon: String

    var body: some View {
        Panel {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(Palette.amber)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(detail).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }
}

struct MissingMole: View {
    var body: some View {
        MessagePanel(title: L("Mole não encontrado"),
                     detail: L("Abra Atualizações para instalar o Mole com o Homebrew ou localizar o executável."),
                     icon: "terminal")
    }
}

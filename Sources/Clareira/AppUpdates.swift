import SwiftUI

@MainActor
final class AppUpdates: ObservableObject {
    static let preference = "ClareiraAutomaticChecks"
    static let releases = URL(string: "https://github.com/Rodriguinaraujo/Clareira/releases/latest")!
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "local"
    @Published private(set) var checking = false
    @Published private(set) var available: String?
    @Published private(set) var hasFeed = false
    @Published private(set) var failed = false
    @Published private(set) var checked = false
    var busy: () -> Bool = { false }
    var started: Bool { schedule != nil }
    private var schedule: Task<Void, Never>?
    @Published private(set) var installing = false
    @Published private(set) var launchFailed = false

    func scheduleChecks(_ enabled: Bool) {
        schedule?.cancel()
        schedule = nil
        guard enabled, GitHubRelease.components(version) != nil else { return }
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                do { try await Task.sleep(for: .seconds(86400)) } catch { return }
            }
        }
    }

    func check() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            let release = try await GitHubRelease.latest()
            try Task.checkCancellation()
            available = try release.newerVersion(than: version)
            hasFeed = release.hasFeed
            checked = true
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    func install() {
        guard available != nil, hasFeed, !checking, !failed, !busy() else { return }
        guard !installing else { return }
        let agent = Process()
        agent.executableURL = Bundle.main.bundleURL.appendingPathComponent(
            "Contents/Helpers/ClareiraUpdate.app/Contents/MacOS/ClareiraUpdate")
        agent.arguments = ["-AppleLanguages", AppLanguage.current == .portuguese ? "(pt-BR)" : "(en)"]
        installing = true
        launchFailed = false
        Task {
            let success = await Task.detached {
                do { try agent.run() } catch { return false }
                agent.waitUntilExit()
                return agent.terminationStatus == 0
            }.value
            launchFailed = !success
            installing = false
        }
    }
}

struct ClareiraUpdatePanel: View {
    @ObservedObject var updates: AppUpdates
    @AppStorage(AppUpdates.preference) private var automatic = true
    let disabled: Bool
    let openImage: () -> Void

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Label("Clareira", systemImage: "leaf.fill").font(.title2.bold())
                    Spacer()
                    Text(L("Versão ") + updates.version).foregroundStyle(.secondary)
                }
                Toggle(L("Verificar no GitHub ao abrir e a cada 24 horas"), isOn: $automatic)
                    .toggleStyle(.switch).controlSize(.small)
                if updates.launchFailed {
                    Text(L("Não foi possível abrir o atualizador.")).foregroundStyle(Palette.amber)
                }
                if updates.installing {
                    ProgressView(L("Atualizar Clareira…")).controlSize(.small)
                } else if updates.checking {
                    ProgressView(L("Verificando…")).controlSize(.small)
                } else if updates.failed {
                    Text(L("Não foi possível consultar o GitHub. Tente novamente.")).foregroundStyle(Palette.amber)
                } else if let version = updates.available {
                    Label(L("Clareira %@ disponível", version), systemImage: "arrow.down.circle.fill").foregroundStyle(Palette.teal)
                    if updates.hasFeed {
                        Text(L("Salve seu trabalho e coloque a ventoinha em Auto. Confirme a instalação na próxima janela.")).foregroundStyle(.secondary)
                        Button(L("Atualizar Clareira…"), systemImage: "arrow.down.app") { updates.install() }
                            .buttonStyle(.borderedProminent).tint(Palette.forest)
                            .disabled(disabled || updates.busy())
                    } else {
                        Text(L("Esta versão exige instalação manual pelo GitHub."))
                    }
                } else if updates.checked {
                    Label(L("O Clareira está atualizado."), systemImage: "checkmark.circle.fill").foregroundStyle(Palette.teal)
                }
                HStack {
                    Link(L("Ver versão no GitHub"), destination: AppUpdates.releases)
                    Spacer()
                    Button(L("Abrir atualização .dmg…"), systemImage: "opticaldisc", action: openImage).disabled(disabled)
                }
            }
        }
    }
}

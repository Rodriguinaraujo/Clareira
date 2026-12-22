import SwiftUI
import UniformTypeIdentifiers

extension Workspace {
    func runBrew(approvedInstall: URL? = nil) async {
        if let approvedInstall {
            await checkMole(force: true)
            guard installation == nil, MoleInstallation.brew(for: nil) == approvedInstall else {
                updateNotice = installation == nil ? "O caminho do Homebrew mudou. Verifique a instalação." : "O Mole já foi localizado."
                return
            }
        }
        guard !working, let brew = MoleInstallation.brew(for: installation) else { return }
        let before = moleVersion
        let action = installation == nil ? "install" : "upgrade"
        updatingMole = true
        updateNotice = ""
        let result = await Task.detached {
            let process = Process()
            let output = Pipe()
            process.executableURL = brew
            process.arguments = [action, "mole"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = output
            process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = brew.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin"
            env["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"
            env["HOMEBREW_NO_ENV_HINTS"] = "1"
            process.environment = env
            do { try process.run() } catch { return "Não foi possível iniciar o Homebrew." }
            let log = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0 { return "" }
            return "O Homebrew não concluiu a operação.\n" + String(Mole.plainText(String(decoding: log, as: UTF8.self)).suffix(600))
        }.value
        updatingMole = false
        await checkMole(force: true)
        if !result.isEmpty { updateNotice = result }
        else if let moleVersion {
            updateNotice = before == moleVersion ? "O Homebrew manteve a versão \(moleVersion)." : "Mole \(moleVersion) pronto para uso."
        } else { updateNotice = "O Homebrew terminou, mas o Mole não foi validado. Confira o executável." }
    }
}

struct UpdatesView: View {
    @ObservedObject var model: Workspace
    let blocked: Bool
    private var installing: Bool { model.installation == nil }
    private var brew: URL? { MoleInstallation.brew(for: model.installation) }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "local" }

    var body: some View {
        Page(title: "Atualizações", subtitle: "Gerencie o Clareira e a instalação local do Mole.") {
            Button("Verificar agora", systemImage: "arrow.clockwise") {
                model.updateNotice = ""
                Task { await model.checkMole(force: true) }
            }.controlSize(.large).disabled(model.working || blocked)
        } content: {
            Panel {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("Mole", systemImage: "terminal").font(.title2.bold())
                        Spacer()
                        if model.checkingMole || model.updatingMole {
                            ProgressView().controlSize(.small)
                            Text(model.updatingMole ? "Executando Homebrew…" : "Verificando…")
                        } else if let version = model.moleVersion {
                            Label("Versão \(version)", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.teal)
                        } else { Text(installing ? "Não encontrado" : "Verificação pendente").foregroundStyle(Palette.amber) }
                    }
                    if let path = model.installation?.url.path {
                        Text(path).font(.callout.monospaced()).textSelection(.enabled)
                    }
                    if !model.checkError.isEmpty { Text(model.checkError).foregroundStyle(Palette.amber) }
                    if let brew {
                        Text("Homebrew • " + brew.path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    } else if installing {
                        Link("Obter o Homebrew", destination: URL(string: "https://brew.sh/pt-br/")!)
                    } else { Text("Esta instalação não está vinculada a um Homebrew detectado.") }
                    Divider()
                    HStack {
                        if brew != nil {
                            Button(installing ? "Instalar Mole…" : "Atualizar Mole…") { model.confirmBrew = true }
                                .buttonStyle(.borderedProminent).tint(Palette.forest)
                        }
                        Button("Localizar Mole…", action: model.locateMole)
                        Spacer()
                        if let date = model.checkedAt {
                            Text("Verificação local às " + date.formatted(date: .omitted, time: .standard))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.controlSize(.large).disabled(model.working || blocked)
                    if !model.updateNotice.isEmpty { Text(model.updateNotice).textSelection(.enabled) }
                }
            }
            Panel {
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Label("Clareira", systemImage: "leaf.fill").font(.title2.bold())
                        Spacer()
                        Text("Versão " + version).foregroundStyle(.secondary)
                    }
                    Text("Escolha o novo arquivo .dmg. Encerre o Clareira e arraste o app para Aplicativos, substituindo a cópia anterior. O histórico fica salvo separadamente.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Abrir atualização .dmg…", systemImage: "opticaldisc", action: openImage)
                        .controlSize(.large).disabled(model.working || blocked)
                }
            }
            if FileManager.default.fileExists(atPath: FanIPC.plist) && !FanInstaller.installed {
                MessagePanel(title: "Controle da ventoinha",
                             detail: "Após instalar esta versão, use Janela → Instalar ou reparar controle da ventoinha. A nova assinatura requer autorização uma vez.",
                             icon: "fan")
            }
        }
        .alert(installing ? "Instalar o Mole?" : "Atualizar o Mole?", isPresented: $model.confirmBrew) {
            Button("Cancelar", role: .cancel) {}
            Button(installing ? "Instalar" : "Atualizar") { Task { await model.runBrew() } }
        } message: {
            Text("O Homebrew pode baixar o Mole e suas dependências. Aguarde a conclusão antes de encerrar o Clareira.\n\n\(brew?.path ?? "brew") \(installing ? "install" : "upgrade") mole")
        }
    }

    private func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dmg") ?? .diskImage]
        panel.message = "Selecione uma imagem do Clareira de uma fonte confiável."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if !NSWorkspace.shared.open(url) { model.updateNotice = "Não foi possível abrir a imagem de disco." }
    }
}

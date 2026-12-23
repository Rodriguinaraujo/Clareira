import SwiftUI

@MainActor
final class FanControl: ObservableObject {
    @Published private(set) var installed = FanInstaller.installed
    @Published private(set) var manual = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    private var broker: NSXPCConnection?
    private var channel: NSXPCConnection?
    private var generation = UUID()
    private var polling: Task<Void, Never>?

    func cancel() {
        generation = UUID()
        polling?.cancel()
        channel?.invalidate()
        channel = nil
        broker?.invalidate()
        broker = nil
        manual = false
        busy = false
    }

    func manage(remove: Bool, then choice: FanMode? = nil) {
        guard !busy else { return }
        if manual || FanState(ThermalSensors()).mode == 1 {
            alert(L("Volte ao modo Auto antes de alterar o serviço."))
            return
        }
        cancel()
        busy = true
        message = nil
        Task {
            let success = await Task.detached { FanInstaller.manage(remove: remove) }.value
            installed = FanInstaller.installed
            busy = false
            if success, let choice { select(choice) }
            else if success { alert(remove ? L("Serviço removido.") : L("Serviço da ventoinha instalado.")) }
            else { alert(L("Operação cancelada ou falha ao gerenciar o serviço da ventoinha.")) }
        }
    }

    private func alert(_ text: String) {
        let alert = NSAlert()
        alert.messageText = L("Ventoinha do Clareira")
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func disconnected(_ token: UUID) {
        guard generation == token else { return }
        cancel()
        message = L("Serviço desconectado. Verifique o modo Auto e repare o serviço pelo menu Janela.")
    }

    private func failure(_ token: UUID) -> @Sendable () -> Void {
        { [weak self] in Task { @MainActor in self?.disconnected(token) } }
    }

    private func proxy() -> FanProtocol? {
        let fail = failure(generation)
        return channel?.remoteObjectProxyWithErrorHandler { _ in fail() } as? FanProtocol
    }

    func select(_ choice: FanMode) {
        guard !busy else { return }
        guard installed else { manage(remove: false, then: choice); return }
        let token = generation
        busy = true
        message = nil
        polling?.cancel()
        if channel != nil { send(choice, token: token); return }
        guard let client = FanInstaller.client, let initial = FanInstaller.initialClient,
              let helper = FanInstaller.helper else { disconnected(token); return }
        Task { [self] in
            let signature = await FanTicket.load(client: client, initial: initial)
            guard token == generation else { return }
            guard let signature else {
                busy = false
                message = L("Não foi possível validar esta versão. Confira a internet e use uma versão oficial do Clareira.")
                return
            }
            let fail = failure(token)
            let connection = NSXPCConnection(machServiceName: FanIPC.name, options: .privileged)
            connection.remoteObjectInterface = NSXPCInterface(with: FanBrokerProtocol.self)
            connection.setCodeSigningRequirement("cdhash H\"\(helper)\"")
            connection.interruptionHandler = fail
            connection.invalidationHandler = fail
            broker = connection
            connection.resume()
            guard let remote = connection.remoteObjectProxyWithErrorHandler({ _ in fail() }) as? FanBrokerProtocol
            else { disconnected(token); return }
            remote.connect(client, signature: signature) { @Sendable [weak self] endpoint in
                guard let endpoint else { fail(); return }
                let session = NSXPCConnection(listenerEndpoint: endpoint)
                session.setCodeSigningRequirement("cdhash H\"\(helper)\"")
                session.remoteObjectInterface = NSXPCInterface(with: FanProtocol.self)
                session.interruptionHandler = fail
                session.invalidationHandler = fail
                Task { @MainActor in
                    guard let self, self.generation == token else { session.invalidate(); return }
                    self.channel = session
                    session.resume()
                    self.send(choice, token: token)
                }
            }
        }
    }

    private func send(_ choice: FanMode, token: UUID) {
        guard let remote = proxy() else { disconnected(token); return }
        remote.select(choice.rawValue) { @Sendable [weak self] result in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.busy = false
                self.manual = result == 0 && choice != .auto
                if result == 2 { self.message = L("Falha ao restaurar Auto. O serviço continuará tentando.") }
                else if result != 0 { self.message = L("Modo indisponível. Confira a temperatura e a rotação.") }
                if self.manual { self.watch(token) }
            }
        }
    }

    private func watch(_ token: UUID) {
        polling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, self.generation == token, self.manual, !self.busy else { return }
                self.proxy()?.status { @Sendable [weak self] mode in
                    Task { @MainActor in
                        guard let self, self.generation == token, !self.busy else { return }
                        if mode == FanMode.auto.rawValue { self.manual = false }
                    }
                }
            }
        }
    }
}

struct FanCard: View {
    @ObservedObject var control: FanControl
    let reading: MenuReading

    private var state: FanState { reading.fan }
    private var speed: Double? {
        state.rpm ?? reading.status.thermal?.fanSpeed.flatMap { $0 > 0 ? $0 : nil }
    }
    private var active: FanMode? {
        if state.mode == 0 { return .auto }
        guard state.mode == 1, let maximum = state.maximum else { return nil }
        return [FanMode.cool, .max].first { $0.target(maximum: maximum) == state.target }
    }
    private var caption: String {
        if control.busy { return L("Aguarde…") }
        if !control.installed && state.supported { return L("Autorize no primeiro uso") }
        if active == .auto { return L("Controlado pelo macOS") }
        if state.mode == 1 {
            return control.manual == false ? L("Controle manual") : L("Manual • até 5 min")
        }
        return speed == nil ? L("Sem leitura") : L("Somente leitura")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "fan").foregroundStyle(.orange)
                Text(L("Ventoinha")).fontWeight(.semibold)
                Spacer(minLength: 1)
                if let speed, let maximum = state.maximum, maximum > 0 {
                    Text(L("Giro %@%%", Int((100 * speed / maximum).rounded())))
                        .padding(.horizontal, 4).background(.primary.opacity(0.08), in: Capsule())
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(speed.map { Int($0.rounded()).formatted(.number.locale(AppLanguage.locale)) } ?? "—")
                    .font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit()
                Text("RPM").foregroundStyle(.secondary)
            }
            HStack(spacing: 3) {
                ForEach(FanMode.allCases, id: \.self) { mode in
                    Button { control.select(mode) } label: {
                        Text(L(mode.rawValue)).padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.orange.opacity(active == mode ? 0.38 : 0.09), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(control.busy || active == mode || !state.supported ||
                        (mode != .auto && !control.manual && !state.canStart(mode, cpu: reading.cpuTemperature)))
                    .help(mode == .auto ? L("Devolver o controle ao macOS") :
                        L("Até 5 minutos a %@%% da rotação máxima. Autorização na instalação.", mode == .cool ? 70 : 100))
                }
            }
            Text(caption).foregroundStyle(.secondary)
        }
        .font(.caption2).lineLimit(1).minimumScaleFactor(0.78)
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }
}

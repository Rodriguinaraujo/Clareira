import SwiftUI

enum Optimization: String, CaseIterable, Identifiable, Sendable {
    case finder = "cache_refresh"
    case databases = "sqlite_vacuum"
    case stores = "prevent_network_dsstore"
    case overrides = "legacy_overrides_audit"
    case spotlight = "spotlight_orphan_rules_cleanup"
    case favorites = "shared_file_list_repair"
    case preferences = "fix_broken_configs"
    case windows = "saved_state_cleanup"
    case notifications = "notification_cleanup"
    case usage = "coreduet_cleanup"
    case downloads = "quarantine_cleanup"
    case login = "login_items_audit"
    case agents = "launch_agents_cleanup"

    var id: Self { self }
    enum Group: String, CaseIterable {
        case maintenance = "Manutenção"
        case settings = "Ajustes e reparos"
        case history = "Históricos e estados salvos"
        case audit = "Diagnósticos"
    }

    var group: Group {
        switch self {
        case .finder, .databases: .maintenance
        case .stores, .overrides, .spotlight, .favorites, .preferences: .settings
        case .windows, .notifications, .usage, .downloads: .history
        case .login, .agents: .audit
        }
    }

    var title: String {
        switch self {
        case .finder: L("Atualizar miniaturas e ícones")
        case .databases: L("Compactar bancos de dados")
        case .stores: L("Evitar arquivos .DS_Store")
        case .overrides: L("Restaurar ajustes do macOS")
        case .spotlight: L("Limpar regras do Spotlight")
        case .favorites: L("Reparar listas do Finder")
        case .preferences: L("Redefinir preferências corrompidas")
        case .windows: L("Remover estados antigos de janelas")
        case .notifications: L("Limpar notificações antigas")
        case .usage: L("Limpar histórico de uso")
        case .downloads: L("Apagar histórico de downloads do Gatekeeper")
        case .login: L("Verificar itens de início de sessão")
        case .agents: L("Verificar agentes em segundo plano")
        }
    }

    var detail: String {
        switch self {
        case .finder: L("Limpa os caches de miniaturas e ícones sem passar pela Lixeira. As primeiras prévias podem demorar mais.")
        case .databases: L("Recupera espaço interno de bancos SQLite elegíveis. Feche Mail, Safari e Mensagens antes de executar.")
        case .stores: L("Altera o Finder para evitar novos arquivos de configuração de pastas em volumes de rede e USB. O ajuste é persistente.")
        case .overrides: L("Remove ajustes antigos que desativam o App Nap ou a verificação de imagens de disco. O macOS volta a usar os padrões.")
        case .spotlight: L("Exclui regras de pesquisa de aplicativos que o Spotlight já não encontra instalados.")
        case .favorites: L("Exclui listas corrompidas para que o Finder as recrie. Atalhos personalizados podem ser perdidos.")
        case .preferences: L("Exclui arquivos de preferências inválidos de apps de terceiros. Os apps afetados podem voltar à configuração inicial.")
        case .windows: L("Exclui estados de aplicativos salvos há mais de 30 dias. As janelas afetadas deixam de ser restauradas.")
        case .notifications: L("Se o banco estiver grande, apaga notificações entregues há mais de 30 dias e compacta o banco.")
        case .usage: L("Se o banco de atividade estiver grande, apaga registros de uso com mais de 90 dias.")
        case .downloads: L("Apaga todos os registros locais de origem de downloads do Gatekeeper. Os arquivos baixados são mantidos.")
        case .login: L("Procura referências a aplicativos ausentes. Apenas verifica os itens de início de sessão e pode pedir acesso aos Eventos do Sistema.")
        case .agents: L("Verifica se os agentes da sua Biblioteca apontam para programas ausentes. Apenas informa se encontrou problemas.")
        }
    }

    var permanent: Bool {
        group == .history || [.preferences, .favorites, .spotlight].contains(self)
    }
}

enum OptimizationResult: String, Sendable {
    case applied, unchanged, skipped, unavailable, attention, failed, interrupted

    func label(preview: Bool) -> String {
        switch self {
        case .applied: preview ? L("Alteração prevista") : L("Aplicada")
        case .unchanged: L("Nenhuma alteração necessária")
        case .skipped: L("Ignorada por proteção ou condição do sistema")
        case .unavailable: L("Indisponível neste Mac ou sem acesso")
        case .attention: L("Revisar em Ajustes do Sistema › Geral › Itens de Início")
        case .failed: L("Falha na tarefa • verifique as permissões")
        case .interrupted: L("Execução interrompida • resultado desconhecido")
        }
    }
}

@MainActor
final class Optimizer: ObservableObject {
    @Published var selected = Set<Optimization>()
    @Published var confirming = false
    @Published private(set) var running: Optimization?
    @Published private(set) var results: [Optimization: OptimizationResult] = [:]
    @Published private(set) var preview = false

    var selection: [Optimization] { Optimization.allCases.filter(selected.contains) }

    func run(_ workspace: Workspace, preview: Bool) async {
        let tasks = selection
        guard running == nil, !workspace.working, let installation = workspace.installation,
              !tasks.isEmpty else { return }
        results.removeAll()
        self.preview = preview
        for task in tasks {
            running = task
            do {
                results[task] = try await Mole.optimize(installation, task: task, preview: preview)
            } catch {
                results[task] = .interrupted
                break
            }
        }
        if !preview {
            selected.removeAll()
            if tasks.contains(where: { $0.group != .audit }) { workspace.invalidateFileViews() }
        }
        running = nil
    }
}

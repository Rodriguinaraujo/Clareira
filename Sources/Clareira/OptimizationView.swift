import SwiftUI

struct OptimizationView: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var optimizer: Optimizer

    private var busy: Bool { optimizer.running != nil || workspace.working }

    var body: some View {
        VStack(spacing: 0) {
            Page(title: L("Otimização"), subtitle: L("Tarefas do Mole disponíveis sem acesso de administrador.")) {
                Button(L("Desmarcar tudo")) { optimizer.selected.removeAll() }
                    .disabled(optimizer.selected.isEmpty || busy)
            } content: {
                if workspace.installation == nil {
                    MissingMole()
                } else {
                    if !optimizer.results.isEmpty && optimizer.running == nil {
                        summary
                    }
                    ForEach(Optimization.Group.allCases, id: \.self) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L(group.rawValue)).font(.title3.bold())
                            Panel {
                                VStack(spacing: 14) {
                                    let tasks = Optimization.allCases.filter { $0.group == group }
                                    ForEach(tasks) { task in
                                        if task != tasks.first { Divider() }
                                        row(task)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Divider()
            HStack(spacing: 12) {
                if let running = optimizer.running {
                    ProgressView().controlSize(.small)
                    Text(L("%@ de %@ • %@", optimizer.results.count + 1, optimizer.selection.count, running.title))
                        .lineLimit(1)
                } else {
                    Text(optimizer.selected.count == 1 ? L("1 tarefa selecionada") : L("%@ tarefas selecionadas", optimizer.selected.count))
                        .font(.headline)
                }
                Spacer()
                Button(L("Simular")) { Task { await optimizer.run(workspace, preview: true) } }
                    .help(L("Verificar as tarefas selecionadas sem aplicar alterações"))
                Button(L("Revisar e executar…")) { optimizer.confirming = true }
                    .buttonStyle(.borderedProminent).tint(Palette.forest)
            }
            .disabled(busy || optimizer.selected.isEmpty || workspace.installation == nil)
            .controlSize(.large).padding(.horizontal, 28).padding(.vertical, 16)
            .background(.regularMaterial)
        }
        .alert(L("Executar as tarefas selecionadas?"), isPresented: $optimizer.confirming) {
            Button(L("Cancelar"), role: .cancel) {}
            Button(L("Executar agora"), role: optimizer.selection.contains(where: \.permanent) ? .destructive : nil) {
                Task { await optimizer.run(workspace, preview: false) }
            }
        } message: {
            let warning = optimizer.selection.contains(where: \.permanent)
                ? L("\n\nA seleção inclui exclusões permanentes, sem passar pela Lixeira.") : ""
            Text(optimizer.selection.map { "• " + $0.title }.joined(separator: "\n") + warning)
        }
    }

    private var summary: some View {
        let results = optimizer.results
        let problems = results.values.filter { [.failed, .interrupted, .attention].contains($0) }.count
        let changes = results.values.filter { $0 == .applied }.count
        return VStack(alignment: .leading, spacing: 6) {
            Text(optimizer.preview ? L("Última simulação") : L("Última execução")).font(.headline)
            Text(L("Tarefas avaliadas • %@    %@ • %@    Pendências • %@", results.count,
                   optimizer.preview ? L("Alterações previstas") : L("Aplicadas"), changes, problems))
            if results.values.contains(.interrupted) {
                Text(L("As tarefas seguintes foram interrompidas. Verifique a instalação e a versão do Mole."))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
    }

    private func row(_ task: Optimization) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle(task.title, isOn: Binding(get: { optimizer.selected.contains(task) }, set: { selected in
                if selected { optimizer.selected.insert(task) } else { optimizer.selected.remove(task) }
            })).labelsHidden().toggleStyle(.checkbox).disabled(busy)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(task.title).font(.headline)
                    Spacer()
                    if task.permanent {
                        Label(L("Exclusão permanente"), systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(Palette.amber)
                    }
                }
                Text(task.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if optimizer.running == task {
                    ProgressView().controlSize(.small)
                } else if let result = optimizer.results[task] {
                    let issue = [OptimizationResult.failed, .interrupted, .attention].contains(result)
                    Label((optimizer.preview ? L("Simulação • ") : L("Execução • ")) + result.label(preview: optimizer.preview),
                          systemImage: issue ? "exclamationmark.circle" : "info.circle")
                        .foregroundStyle(issue ? Palette.amber : Palette.teal).font(.callout)
                }
            }
        }
    }
}

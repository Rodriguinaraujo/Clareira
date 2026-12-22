import SwiftUI

struct CleanupView: View {
    @ObservedObject var model: Workspace

    var body: some View {
        Page(title: L("Limpeza"), subtitle: L("Escolha as categorias ou revise cada item.")) {
            Button { Task { await model.preview() } } label: {
                Label(L("Gerar prévia"), systemImage: "magnifyingglass")
            }
            .controlSize(.large).buttonStyle(.borderedProminent).tint(Palette.forest)
            .disabled(model.installation == nil || model.cleanup.busy || model.moving)
        } content: {
            if model.installation == nil { MissingMole() } else { content }
        }
        .alert(L("Mover para a Lixeira?"), isPresented: $model.confirmingCleanup) {
            Button(L("Cancelar"), role: .cancel) {}
            Button(L("Mover para a Lixeira"), role: .destructive) { Task { await model.clean() } }
        } message: {
            Text(L("%@ • %@\nAs pastas selecionadas incluem todo o conteúdo. O espaço será liberado ao esvaziar a Lixeira.", model.selection.countLabel, displayBytes(model.selection.totalBytes)))
        }
    }

    @ViewBuilder private var content: some View {
        switch model.cleanup {
        case .idle:
            ContentUnavailableView(L("Revise antes de limpar"), systemImage: "sparkles",
                                   description: Text(L("Gere uma prévia para ver caches e registros que podem ir para a Lixeira.")))
                .frame(minHeight: 300)
        case .previewing:
            Panel { ProgressView(L("Identificando e medindo os itens…")) }
        case let .ready(preview):
            if preview.items.isEmpty {
                ContentUnavailableView(L("Nenhum item disponível"), systemImage: "checkmark.circle",
                                       description: Text(L("A prévia não encontrou caches ou registros elegíveis.")))
            } else {
                review(preview.items)
            }
            if preview.skipped > 0 {
                Text(L("Itens ignorados por localização, tamanho desconhecido ou falha de validação (%@)", preview.skipped))
                    .font(.callout).foregroundStyle(.secondary)
            }
        case let .cleaning(done, total):
            Panel {
                ProgressView(value: Double(done), total: Double(total)) {
                    Text(L("Movendo para a Lixeira • %@ de %@", done, total))
                }
            }
        case let .finished(report):
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    Label(report.failed.isEmpty ? L("Limpeza concluída") : L("Limpeza com pendências"), systemImage: report.failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle").font(.title2.bold())
                        .foregroundStyle(Palette.teal)
                    Text(L("Itens na Lixeira • %@ • %@", report.moved, displayBytes(report.bytes)))
                    Text(L("O espaço será liberado ao esvaziar a Lixeira.")).foregroundStyle(.secondary)
                    if !report.failed.isEmpty {
                        Text(L("Itens alterados ou inacessíveis (%@)", report.failed.count)).font(.headline)
                        Text(report.failed.joined(separator: "\n")).textSelection(.enabled)
                    }
                }
            }
        case let .failed(error):
            MessagePanel(title: L("Prévia indisponível"), detail: error, icon: "exclamationmark.triangle")
        }
    }

    private func review(_ items: [Candidate]) -> some View {
        let selection = model.selection
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("Seleção • %@", selection.countLabel)).foregroundStyle(.secondary)
                    Text(displayBytes(selection.totalBytes)).font(.system(size: 27, weight: .bold, design: .rounded))
                }
                Spacer()
                Button(L("Mover para a Lixeira…"), systemImage: "trash") { model.confirmingCleanup = true }
                    .buttonStyle(.borderedProminent).tint(Palette.forest).controlSize(.large)
                    .disabled(selection.isEmpty || model.scanning || model.moving)
            }
            .padding(20).background(Palette.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Text(L("Total estimado • %@", displayBytes(items.totalBytes))).font(.headline)
                Spacer()
                Button(selection.count == items.count ? L("Desmarcar tudo") : L("Selecionar tudo")) {
                    model.selected = selection.count == items.count ? [] : Set(items.map(\.id))
                }.buttonStyle(.link)
            }
            ForEach(Category.allCases) { category in
                let members = items.filter { $0.category == category }
                if !members.isEmpty { categoryRow(category, members) }
            }
            Text(L("O espaço só será liberado depois que você esvaziar a Lixeira."))
                .foregroundStyle(.secondary)
        }
    }

    private func categoryRow(_ category: Category, _ items: [Candidate]) -> some View {
        let ids = Set(items.map(\.id))
        let count = model.selected.intersection(ids).count
        let expanded = model.expanded.contains(category)
        return Panel {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Toggle(isOn: Binding(get: { count == items.count }, set: { enabled in
                        if enabled { model.selected.formUnion(ids) } else { model.selected.subtract(ids) }
                    })) { Text(L(category.rawValue)) }
                        .toggleStyle(.checkbox).labelsHidden()
                    Button {
                        if expanded { model.expanded.remove(category) } else { model.expanded.insert(category) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: category.icon).foregroundStyle(Palette.teal)
                                .frame(width: 34, height: 34)
                                .background(Palette.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L(category.rawValue)).font(.headline)
                                Text(L("Seleção • %@ de %@", count, items.count)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(displayBytes(items.totalBytes)).monospacedDigit().fontWeight(.medium)
                            Image(systemName: expanded ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if expanded {
                    ForEach(items) { item in
                        Divider()
                        HStack {
                            Toggle(isOn: Binding(get: { model.selected.contains(item.id) }, set: { enabled in
                                if enabled { model.selected.insert(item.id) } else { model.selected.remove(item.id) }
                            })) {
                                Text((item.id as NSString).abbreviatingWithTildeInPath)
                                    .font(.callout).lineLimit(2).truncationMode(.middle).help(item.id)
                            }
                            Spacer()
                            Text(displayBytes(item.bytes)).foregroundStyle(.secondary)
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([item.url])
                            } label: { Image(systemName: "magnifyingglass") }
                                .help(L("Mostrar no Finder")).buttonStyle(.plain)
                        }.padding(.leading, 23)
                    }
                }
            }
        }
    }
}

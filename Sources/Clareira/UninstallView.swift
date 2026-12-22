import SwiftUI
import UniformTypeIdentifiers

struct UninstallView: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var tool: Uninstaller

    var body: some View {
        Page(title: L("Desinstalador"), subtitle: L("Revise o aplicativo e os dados associados antes de remover.")) {
            if tool.review != nil {
                Button(L("Aplicativos"), systemImage: "chevron.left") {
                    tool.review = nil
                    tool.message = nil
                    tool.selected.removeAll()
                }.controlSize(.large).disabled(tool.progress != nil)
            } else {
                Button(L("Escolher app…"), action: tool.choose).controlSize(.large).disabled(tool.progress != nil)
            }
        } content: {
            if let message = tool.message {
                Panel {
                    HStack(alignment: .top) {
                        Text(message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(L("Fechar"), systemImage: "xmark") { tool.message = nil }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                }
            }
            if let progress = tool.progress {
                Panel { ProgressView(progress).controlSize(.small) }
            } else if let review = tool.review {
                details(review)
            } else {
                inventory
            }
        }
        .task(id: workspace.installation?.url) {
            if let installation = workspace.installation, tool.loadedFrom != installation {
                tool.review = nil
                tool.selected.removeAll()
                await tool.load(installation)
            }
        }
        .alert(L("Mover a seleção para a Lixeira?"), isPresented: $tool.confirmation) {
            Button(L("Cancelar"), role: .cancel) {}
            Button(L("Mover para a Lixeira"), role: .destructive) {
                Task { await tool.remove(from: workspace) }
            }
        } message: {
            Text(confirmationText)
        }
    }

    private var confirmationText: String {
        let names = tool.selection.map { L($0.title) }.joined(separator: ", ")
        return L("%@ • %@ de %@\n%@\n\nAs pastas incluem todo o conteúdo e podem conter dados pessoais.",
                 tool.review?.app.name ?? "", tool.selection.count, tool.review?.items.count ?? 0, names)
    }

    private var inventory: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                TextField(L("Buscar por nome ou identificador"), text: $tool.search)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                Button(L("Atualizar"), systemImage: "arrow.clockwise") {
                    if let installation = workspace.installation { Task { await tool.load(installation) } }
                }
                .controlSize(.large).disabled(workspace.installation == nil)
            }
            if workspace.installation == nil { MissingMole() }
            let apps = tool.filtered
            Text(apps.isEmpty ? L("Nenhum aplicativo encontrado") : L("Aplicativos disponíveis (%@)", apps.count))
                .font(.headline)
            LazyVStack(spacing: 0) {
                ForEach(apps) { app in
                    Button {
                        Task { await tool.inspect(app) }
                    } label: {
                        HStack(spacing: 13) {
                            icon(app, size: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.name).font(.headline)
                                Text(app.path).lineLimit(1).truncationMode(.middle)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if app.source == "Homebrew" { Text("Homebrew").foregroundStyle(.secondary) }
                            Text(L("Revisar")).foregroundStyle(Palette.teal)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if app.id != apps.last?.id { Divider().padding(.leading, 64) }
                }
            }
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 15))
        }
    }

    private func icon(_ app: InstalledApp, size: CGFloat) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
            .resizable().frame(width: size, height: size).accessibilityHidden(true)
    }

    private func details(_ review: AppReview) -> some View {
        let chosen = tool.selection
        let total = chosen.reduce(Int64(0)) { $0 + $1.bytes }
        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 14) {
                icon(review.app, size: 54)
                VStack(alignment: .leading, spacing: 5) {
                    Text(review.app.name).font(.title2.bold())
                    Text(review.app.bundleId).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(displayBytes(total) + (chosen.contains(where: \.partial) ? "+" : ""))
                        .font(.title2.bold()).monospacedDigit()
                    Text(L("Seleção • %@ de %@", chosen.count, review.items.count)).foregroundStyle(.secondary)
                }
            }
            .padding(17).background(Palette.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
            if review.app.source == "Homebrew" {
                Text(L("O envio à Lixeira mantém o registro de instalação no Homebrew.")).foregroundStyle(.secondary)
            }
            if let package = review.items.first { row(package) }
            Text(L("Arquivos associados")).font(.headline)
            if review.shared {
                Text(L("Outra instalação usa o mesmo identificador. Os dados compartilhados foram preservados."))
            } else if review.items.count == 1 {
                Text(L("Nenhum arquivo acessível encontrado pelo identificador do aplicativo.")).foregroundStyle(.secondary)
            } else {
                Text(L("Revise o conteúdo das pastas no Finder. Elas podem incluir documentos, sessões e preferências pessoais."))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(review.items.dropFirst()) { item in row(item) }
            }
            if review.inaccessible || review.items.contains(where: \.partial) {
                Text(L("Alguns caminhos estão inacessíveis. O sinal + indica uma medição parcial.")).foregroundStyle(.secondary)
            }
            HStack {
                Button(L("Desmarcar tudo")) { tool.selected.removeAll() }.disabled(chosen.isEmpty)
                Spacer()
                Button(L("Mover para a Lixeira…"), systemImage: "trash") { tool.confirmation = true }
                    .buttonStyle(.borderedProminent).tint(Palette.forest)
                    .disabled(chosen.isEmpty || workspace.working)
            }.controlSize(.large)
        }
    }

    private func row(_ item: AppItem) -> some View {
        HStack(spacing: 12) {
            Toggle(isOn: Binding(get: { tool.selected.contains(item.id) }, set: { enabled in
                if enabled { tool.selected.insert(item.id) } else { tool.selected.remove(item.id) }
            })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(item.title)).fontWeight(.semibold)
                    Text((item.id as NSString).abbreviatingWithTildeInPath)
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }.toggleStyle(.checkbox)
            Spacer()
            Text(scanSize(item.bytes, status: item.partial ? "partial" : nil)).monospacedDigit()
            Button(L("Mostrar no Finder"), systemImage: "magnifyingglass") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }.labelStyle(.iconOnly).help(L("Mostrar no Finder"))
        }
        .padding(14).background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

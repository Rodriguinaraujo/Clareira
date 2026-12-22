import SwiftUI

struct InstallersView: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject var tool: Installers

    private var busy: Bool { tool.searching || tool.moving || workspace.working }

    var body: some View {
        VStack(spacing: 0) {
            Page(title: L("Instaladores"), subtitle: L("Revise os arquivos por data de modificação.")) {
                if let installation = workspace.installation {
                    HStack {
                        Button(L("Escolher pasta…")) { tool.chooseFolder(installation) }
                        Button(L("Buscar"), systemImage: "magnifyingglass") {
                            Task { await tool.scan(installation, in: tool.folder) }
                        }.buttonStyle(.borderedProminent).tint(Palette.forest)
                    }.controlSize(.large).disabled(busy)
                }
            } content: {
                if let installation = workspace.installation {
                    scope(installation)
                    if let message = tool.message {
                        Panel { Text(message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                    }
                    if tool.searching {
                        ProgressView(L("Procurando instaladores…")).controlSize(.small)
                    } else if tool.scanned {
                        results
                    } else if tool.message == nil {
                        ContentUnavailableView(L("Buscar instaladores antigos"), systemImage: "shippingbox",
                            description: Text(L("Procure imagens de disco e pacotes DMG, PKG, MPKG, ISO, XIP e ZIP com instaladores.")))
                            .frame(minHeight: 260)
                    }
                } else { MissingMole() }
            }
            if tool.scanned {
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(total).font(.title3.bold()).monospacedDigit()
                        Text(L("Seleção • %@ de %@", tool.selected.count, tool.visible.count)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L("Revisar seleção…"), systemImage: "trash") { tool.confirming = true }
                        .buttonStyle(.borderedProminent).tint(Palette.forest).controlSize(.large)
                        .disabled(tool.selected.isEmpty || busy)
                }
                .padding(.horizontal, 28).padding(.vertical, 16).background(.regularMaterial)
            }
        }
        .sheet(isPresented: $tool.confirming) { confirmation }
    }

    private var total: String { displayBytes(tool.selection.reduce(Int64(0)) { $0 + $1.size }) }

    private func scope(_ installation: MoleInstallation) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill").foregroundStyle(Palette.teal)
            VStack(alignment: .leading, spacing: 4) {
                if let folder = tool.folder {
                    Text(folder.path).lineLimit(2).truncationMode(.middle).help(folder.path)
                    Button(L("Voltar aos locais padrão")) {
                        Task { await tool.scan(installation, in: nil) }
                    }.buttonStyle(.link)
                } else {
                    Text(L("Locais padrão do Mole")).font(.headline)
                    Text(L("Downloads, Mesa, Documentos, caches e outras pastas acessíveis."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Picker(L("Idade"), selection: $tool.age) {
                ForEach(InstallerAge.allCases, id: \.self) { age in Text(age.label).tag(age) }
            }.labelsHidden().frame(width: 155)
        }
        .disabled(busy).padding(16)
        .background(Palette.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var results: some View {
        let visible = tool.visible
        if tool.skipped > 0 {
            Text(L("Caminhos ignorados por falha de validação • %@", tool.skipped)).foregroundStyle(.secondary)
        }
        if visible.isEmpty {
            ContentUnavailableView(L("Nenhum instalador neste período"), systemImage: "shippingbox",
                description: Text(tool.files.isEmpty ? L("Tente outra pasta ou verifique as permissões de acesso.") :
                    L("Escolha Todas as datas para ver também os instaladores recentes.")))
        } else {
            VStack(spacing: 12) {
                HStack {
                    Text(L("Mais antigos primeiro")).font(.headline)
                    Spacer()
                    Button(tool.selected.count == visible.count ? L("Desmarcar tudo") : L("Selecionar visíveis")) {
                        tool.selected = tool.selected.count == visible.count ? [] : Set(visible.map(\.id))
                    }.buttonStyle(.link)
                }
                LazyVStack(spacing: 0) {
                    ForEach(visible) { item in
                        HStack(spacing: 12) {
                            Toggle(item.url.lastPathComponent, isOn: Binding(
                                get: { tool.selected.contains(item.id) },
                                set: { enabled in
                                    if enabled { tool.selected.insert(item.id) }
                                    else { tool.selected.remove(item.id) }
                                }
                            )).labelsHidden().toggleStyle(.checkbox)
                            metadata(item)
                            Button(L("Mostrar no Finder"), systemImage: "magnifyingglass") {
                                NSWorkspace.shared.activateFileViewerSelecting([item.url])
                            }.labelStyle(.iconOnly).buttonStyle(.borderless).help(L("Mostrar no Finder"))
                        }.padding(15)
                        if item.id != visible.last?.id { Divider().padding(.horizontal, 15) }
                    }
                }.background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
            }.disabled(busy)
        }
    }

    private func metadata(_ item: Installer) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.url.lastPathComponent).font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(displayBytes(item.size)).monospacedDigit().fixedSize()
            }
            Text(item.url.deletingLastPathComponent().path)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Text(L("Modificado em %@", item.date)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(L("Mover para a Lixeira?")).font(.title2.bold())
            Text(L("Arquivos selecionados • %@    Total • %@", tool.selection.count, total))
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(tool.selection) { item in
                        metadata(item)
                        Divider()
                    }
                }
            }.frame(height: 250)
            Text(L("O espaço será liberado ao esvaziar a Lixeira.")).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(L("Cancelar"), role: .cancel) { tool.confirming = false }.keyboardShortcut(.cancelAction)
                Button(L("Mover para a Lixeira"), role: .destructive) {
                    tool.confirming = false
                    Task { await tool.moveSelection(workspace) }
                }.disabled(busy || tool.selected.isEmpty)
            }.controlSize(.large)
        }.padding(24).frame(width: 560)
    }
}

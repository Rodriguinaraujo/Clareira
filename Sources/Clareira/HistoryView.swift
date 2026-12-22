import SwiftUI

@MainActor
final class HistoryModel: ObservableObject {
    @Published var data = HistoryData()
    @Published var loading = false
    @Published var selected: Cleaning?
    @Published var query = ""

    func refresh() async {
        guard !loading else { return }
        loading = true
        data = await HistoryData.load()
        loading = false
    }
}

struct HistoryView: View {
    @ObservedObject var workspace: Workspace
    @StateObject private var history = HistoryModel()

    var body: some View {
        Page(title: L("Histórico"), subtitle: L("Limpezas do Clareira e registros locais do Mole.")) {
            if history.selected != nil {
                Button(L("Todas as limpezas"), systemImage: "chevron.left") {
                    history.selected = nil
                    history.query = ""
                }.controlSize(.large)
            } else {
                Button(L("Atualizar"), systemImage: "arrow.clockwise") {
                    Task { await history.refresh() }
                }.controlSize(.large).disabled(history.loading)
            }
        } content: {
            if let session = history.selected {
                details(session)
            } else if history.loading {
                ProgressView(L("Lendo o histórico…"))
            } else {
                if history.data.partial {
                    Text(L("Alguns registros não puderam ser lidos.")).foregroundStyle(.secondary)
                }
                if history.data.sessions.isEmpty {
                    ContentUnavailableView(L("Nenhuma limpeza registrada"), systemImage: "clock.arrow.circlepath",
                        description: Text(L("As próximas remoções aparecerão aqui."))).frame(minHeight: 260)
                } else {
                    Text(L("O espaço liberado é uma estimativa das exclusões diretas. Itens enviados à Lixeira ocupam espaço até ela ser esvaziada."))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    LazyVStack(spacing: 13) {
                        ForEach(history.data.sessions) { session in
                            Button { history.selected = session } label: {
                                Panel {
                                    HStack(spacing: 16) {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(session.displayTitle).font(.headline)
                                            Text(session.dateText).foregroundStyle(.secondary)
                                            Text(description(session)).font(.caption).foregroundStyle(Palette.teal)
                                        }
                                        Spacer()
                                        metric(L("Na Lixeira"), session.trashSize)
                                        metric(L("Espaço liberado"), session.freed)
                                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                    }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .id(history.selected?.id)
        .task(id: workspace.cleanup.busy) { await history.refresh() }
    }

    private func description(_ session: Cleaning) -> String {
        let count = session.items.count == 1 ? L("1 registro") : L("%@ registros", session.items.count)
        if session.daily { return count + L(" • Agrupados por dia") }
        if session.incomplete { return count + L(" • Sessão incompleta") }
        return count
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).monospacedDigit()
        }.frame(minWidth: 105, alignment: .trailing)
    }

    private func details(_ session: Cleaning) -> some View {
        let matches = session.items.indices.filter {
            history.query.isEmpty || session.items[$0].path.localizedCaseInsensitiveContains(history.query)
        }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(session.displayTitle).font(.headline)
                    Text(session.dateText).foregroundStyle(.secondary)
                    Text(description(session)).font(.caption)
                }
                Spacer()
                metric(L("Na Lixeira"), session.trashSize)
                metric(L("Espaço liberado"), session.freed)
            }
            .padding(18).background(Palette.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 15))
            if session.items.contains(where: \.trashed) {
                Text(L("O total enviado à Lixeira registra o momento da limpeza. O espaço é liberado ao esvaziá-la."))
                    .foregroundStyle(.secondary)
            }
            TextField(L("Buscar por nome ou caminho"), text: $history.query)
                .textFieldStyle(.roundedBorder).controlSize(.large)
            if matches.isEmpty { Text(L("Nenhum resultado.")).foregroundStyle(.secondary) }
            LazyVStack(spacing: 0) {
                ForEach(matches, id: \.self) { index in
                    let item = session.items[index]
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.trashed ? "trash" : "minus.circle")
                            .foregroundStyle(Palette.teal).frame(width: 20)
                        VStack(alignment: .leading, spacing: 5) {
                            Text((item.path as NSString).lastPathComponent).fontWeight(.semibold)
                            Text(item.path).font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(item.trashed ? L("Enviado à Lixeira") : L("Excluído")).font(.caption)
                            if let bytes = item.bytes {
                                Text(displayBytes(bytes) + (item.partial ? "+" : "")).monospacedDigit()
                            }
                        }.fixedSize()
                    }.padding(14)
                    if index != matches.last { Divider() }
                }
            }.background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

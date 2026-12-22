import AppKit
import Charts
import SwiftUI

struct DiskView: View {
    @ObservedObject var model: Workspace

    var body: some View {
        Page(title: L("Análise de disco"), subtitle: L("Explore o espaço ocupado por arquivos e pastas.")) {
            Button(action: model.chooseFolder) {
                Label(L("Escolher pasta…"), systemImage: "folder")
            }
            .buttonStyle(.borderedProminent).tint(Palette.forest).controlSize(.large)
            .disabled(model.installation == nil || model.scanning || model.moving || model.cleanup.busy)
        } content: {
            if model.installation == nil {
                MissingMole()
            } else if let folder = model.folder {
                navigation(folder)
                if let notice = model.diskNotice {
                    HStack {
                        Text(notice).lineLimit(2).truncationMode(.middle)
                        Spacer()
                        Button(L("Fechar"), systemImage: "xmark") { model.diskNotice = nil }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                    .padding(12).background(Palette.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }
                if model.scanning || model.moving {
                    ProgressView(model.moving ? L("Movendo para a Lixeira…") : L("Analisando a pasta…"))
                } else if let error = model.diskError {
                    MessagePanel(title: L("Não foi possível analisar a pasta"), detail: error,
                                 icon: "exclamationmark.circle")
                } else if let scan = model.scan {
                    results(scan, folder: folder)
                } else {
                    Text(L("Atualize a análise para ver as alterações.")).foregroundStyle(.secondary)
                }
            } else {
                ContentUnavailableView(L("Escolha uma pasta ou volume"), systemImage: "internaldrive",
                                       description: Text(L("Veja a distribuição do espaço e os maiores arquivos nas subpastas.")))
                    .frame(minHeight: 280)
            }
        }
        .alert(item: $model.pendingTrash) { request in
            let item = request.entry
            let note = item.isDir ? L("Todo o conteúdo da pasta será movido, inclusive itens não medidos.") : L("Você pode restaurar o arquivo pelo Finder.")
            return Alert(title: Text(item.isDir ? L("Mover pasta para a Lixeira?") : L("Mover arquivo para a Lixeira?")),
                         message: Text("\(item.path)\n\(item.measuredSize)\n\n\(note)"),
                         primaryButton: .destructive(Text(L("Mover para a Lixeira"))) {
                             Task { await model.trash(request) }
                         }, secondaryButton: .cancel(Text(L("Cancelar"))))
        }
    }

    private func navigation(_ folder: URL) -> some View {
        HStack(spacing: 12) {
            Button(L("Voltar"), systemImage: "chevron.left") {
                if let url = model.back.last { Task { await model.analyze(url, direction: .previous) } }
            }.disabled(model.back.isEmpty).help(L("Voltar"))
            Button(L("Avançar"), systemImage: "chevron.right") {
                if let url = model.forward.last { Task { await model.analyze(url, direction: .next) } }
            }.disabled(model.forward.isEmpty).help(L("Avançar"))
            Button(L("Subir um nível"), systemImage: "arrow.up") {
                Task { await model.analyze(folder.deletingLastPathComponent()) }
            }.disabled(folder.path == "/").help(L("Subir um nível"))
            Divider().frame(height: 17)
            Image(systemName: "folder.fill").foregroundStyle(Palette.teal)
            Text((folder.path as NSString).abbreviatingWithTildeInPath)
                .lineLimit(1).truncationMode(.middle).help(folder.path).textSelection(.enabled)
            Spacer()
            Button(L("Atualizar análise"), systemImage: "arrow.clockwise") {
                Task { await model.analyze(folder, direction: .reload) }
            }.help(L("Atualizar análise"))
        }
        .buttonStyle(.borderless).labelStyle(.iconOnly)
        .disabled(model.scanning || model.moving || model.cleanup.busy)
    }

    private func results(_ scan: DiskScan, folder: URL) -> some View {
        VStack(alignment: .leading, spacing: 17) {
            Distribution(scan: scan)
            if scan.scanStatus == "partial" || scan.scanStatus == "unavailable" {
                Label(L("Medição incompleta. O sinal + indica o mínimo medido."), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
            Picker(L("Exibição"), selection: $model.showingLargest) {
                Text(L("Conteúdo da pasta")).tag(false)
                Text(L("Maiores arquivos")).tag(true)
            }
            .labelsHidden().pickerStyle(.segmented).frame(maxWidth: 355)
            if model.showingLargest {
                if let largest = model.largest {
                    Text(largest.partial ? L("Resultado parcial. Alguns locais estão inacessíveis.") :
                            L("Até 30 arquivos por tamanho, incluindo subpastas e ignorando o interior de pacotes."))
                        .font(.callout).foregroundStyle(.secondary)
                    rows(largest.files)
                } else {
                    ProgressView(L("Buscando nas subpastas…"))
                        .task(id: folder) {
                            let result = try? await LargestFiles.find(in: folder)
                            if !Task.isCancelled && folder == model.folder { model.largest = result }
                        }
                }
            } else {
                rows(scan.entries ?? [])
            }
        }
    }

    @ViewBuilder private func rows(_ entries: [DiskScan.Entry]) -> some View {
        if entries.isEmpty {
            Text(L("Nenhum item encontrado.")).foregroundStyle(.secondary)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    HStack(spacing: 16) {
                        Button {
                            if entry.isDir {
                                Task { await model.analyze(entry.url) }
                            } else {
                                NSWorkspace.shared.activateFileViewerSelecting([entry.url])
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: entry.isDir ? "folder.fill" : "doc.fill")
                                    .foregroundStyle(entry.isDir ? Palette.teal : Color.secondary)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                    if model.showingLargest {
                                        Text(entry.url.deletingLastPathComponent().path)
                                            .font(.caption).foregroundStyle(.secondary)
                                            .lineLimit(1).truncationMode(.middle)
                                    }
                                }
                                Spacer()
                                Text(entry.measuredSize).monospacedDigit()
                                Image(systemName: entry.isDir ? "chevron.right" : "arrow.up.right")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.frame(minHeight: model.showingLargest ? 56 : 44).contentShape(Rectangle())
                        }
                        .help(entry.isDir ? L("Abrir %@", entry.path) : L("Mostrar %@ no Finder", entry.path))
                        Button(L("Mover para a Lixeira"), systemImage: "trash") {
                            model.requestTrash(entry)
                        }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                        .accessibilityLabel(L("Mover %@ para a Lixeira", entry.name))
                        .help(L("Mover para a Lixeira…"))
                    }
                    .buttonStyle(.plain).padding(.horizontal, 16)
                    .disabled(model.cleanup.busy)
                    if entry.id != entries.last?.id { Divider().padding(.horizontal, 16) }
                }
            }
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

private struct Distribution: View {
    struct Slice: Identifiable {
        let id: Int
        let name: String
        let bytes: Int64
        let color: Color
    }

    let scan: DiskScan
    private var slices: [Slice] {
        let colors: [Color] = [Palette.teal, .indigo, .orange, .pink, .cyan]
        var parts = (scan.entries ?? []).prefix(colors.count).enumerated().compactMap { index, entry in
            entry.size > 0 ? Slice(id: index, name: entry.name, bytes: entry.size, color: colors[index]) : nil
        }
        let rest = scan.totalSize - parts.reduce(0) { $0 + $1.bytes }
        if rest > 0 {
            parts.append(Slice(id: colors.count, name: L("Outros itens"), bytes: rest, color: .gray))
        }
        return parts
    }

    var body: some View {
        let parts = slices
        return Panel {
            HStack(spacing: 32) {
                ZStack {
                    if parts.isEmpty {
                        Circle().strokeBorder(Color.secondary.opacity(0.14), lineWidth: 16)
                    } else {
                        Chart(parts) { part in
                            SectorMark(angle: .value(L("Tamanho"), part.bytes),
                                       innerRadius: .ratio(0.77), angularInset: parts.count > 1 ? 1 : 0)
                                .cornerRadius(4).foregroundStyle(part.color)
                        }.accessibilityHidden(true)
                    }
                    VStack(spacing: 3) {
                        Text(scanSize(scan.totalSize, status: scan.scanStatus))
                            .font(.system(size: 19, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        if let count = scan.totalFiles, scan.scanStatus != "unavailable" {
                            Text(count == 1 ? L("1 arquivo") : L("%@ arquivos", count.formatted(.number.locale(AppLanguage.locale))))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.frame(width: 114)
                }.frame(width: 170, height: 170)
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Distribuição do espaço")).font(.headline)
                    if parts.isEmpty { Text(L("Sem dados de tamanho")).foregroundStyle(.secondary) }
                    ForEach(parts) { part in
                        HStack {
                            Circle().fill(part.color).frame(width: 9, height: 9)
                            Text(part.name).lineLimit(1).truncationMode(.middle).help(part.name)
                            Spacer()
                            Text(displayBytes(part.bytes)).monospacedDigit()
                            if scan.totalSize > 0 {
                                Text(displayPercent(Double(part.bytes) * 100 / Double(scan.totalSize)))
                                    .foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
                            }
                        }.font(.callout)
                    }
                }
            }
        }
    }
}

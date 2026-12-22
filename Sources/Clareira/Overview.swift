import SwiftUI

struct OverviewView: View {
    @ObservedObject var model: Workspace

    var body: some View {
        Page(title: L("Visão geral"), subtitle: L("Atualização automática a cada 15 segundos")) {
            Button { Task { await model.refresh() } } label: {
                Label(L("Atualizar"), systemImage: "arrow.clockwise")
            }
            .controlSize(.large)
            .disabled(model.installation == nil || model.refreshing)
        } content: {
            if model.installation == nil { MissingMole() }
            if let error = model.statusError {
                MessagePanel(title: L("Falha na atualização"), detail: error, icon: "exclamationmark.circle")
            }
            if let snapshot = model.snapshot {
                summary(snapshot)
            } else if model.refreshing {
                ProgressView(L("Consultando o Mac…"))
            }
        }
    }

    private func summary(_ snapshot: SystemSnapshot) -> some View {
        let disk = snapshot.disks?.first { $0.mount == "/" } ?? snapshot.disks?.first
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(snapshot.hardware?.model ?? L("Este Mac"), systemImage: "laptopcomputer")
                        .font(.headline)
                    if let total = disk?.total, let used = disk?.used, total > 0, total >= used {
                        Text(displayBytes(total - used) + L(" livres"))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                    }
                    Text([snapshot.hardware?.cpuModel, snapshot.hardware?.osVersion]
                        .compactMap { $0 }.joined(separator: "  ·  "))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                if let score = snapshot.healthScore {
                    VStack(spacing: 2) {
                        Text("\(score)/100").font(.title2.bold()).monospacedDigit()
                        Text(L("Índice do Mole")).font(.caption)
                    }
                    .padding(15)
                    .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .foregroundStyle(.white)
            .padding(26)
            .frame(maxWidth: .infinity, minHeight: 158)
            .background { Landscape() }
            .clipShape(RoundedRectangle(cornerRadius: 20))

            HStack {
                Text(L("Uso de recursos")).font(.title3.bold())
                Spacer()
                if let time = model.snapshotTime {
                    Text(L("Atualizado às ") + time.formatted(Date.FormatStyle(date: .omitted, time: .standard).locale(AppLanguage.locale)))
                        .foregroundStyle(.secondary).font(.caption)
                }
            }
            HStack(spacing: 14) {
                Metric(title: "CPU", icon: "cpu", percent: snapshot.cpu?.usage,
                       detail: snapshot.cpu?.logicalCpu.map { L("%@ núcleos lógicos", $0) } ?? L("Processador"),
                       color: Palette.teal)
                Metric(title: L("Memória"), icon: "memorychip", percent: snapshot.memory?.usedPercent,
                       detail: usage(snapshot.memory?.used, snapshot.memory?.total), color: .indigo)
                Metric(title: L("Disco"), icon: "internaldrive", percent: disk?.usedPercent,
                       detail: usage(disk?.used, disk?.total), color: .orange)
            }
            HStack(spacing: 14) {
                shortcut(L("Analisar uma pasta"), "folder.fill", .disk)
                shortcut(L("Revisar limpeza"), "sparkles", .cleanup)
            }
            if !model.snapshotWarning.isEmpty {
                Text(L("Alguns dados do sistema estão indisponíveis.")).foregroundStyle(.secondary)
            }
        }
    }

    private func shortcut(_ title: String, _ icon: String, _ section: Section) -> some View {
        Button { model.section = section } label: {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                Image(systemName: "arrow.right")
            }
            .padding(16)
            .foregroundStyle(Palette.teal)
            .background(Palette.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func usage(_ used: Int64?, _ total: Int64?) -> String {
        guard let used, let total, total > 0 else { return L("Dados indisponíveis") }
        return L("%@ de %@", displayBytes(used), displayBytes(total))
    }
}

struct Landscape: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            context.fill(Path(ellipseIn: CGRect(x: w * 0.61, y: h * 0.2, width: 57, height: 57)),
                         with: .color(Color(red: 1, green: 0.89, blue: 0.6)))
            let hills: [[CGFloat]] = [
                [0.86, 0.82, 0.63, 0.74, 0.52, 0.69, 0.34, 0.53, 0.29],
                [0.9, 0.71, 0.81, 0.55, 0.76, 0.6, 0.8, 0.52, 0.7],
                [0.78, 0.96, 0.83, 0.92, 0.72, 0.91, 0.68, 0.87, 0.57]
            ]
            for (index, points) in hills.enumerated() {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for (step, height) in points.enumerated() {
                    path.addLine(to: CGPoint(x: w * CGFloat(step) / 8, y: height * h))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color([Color.mint.opacity(0.6), Palette.forest, Color(red: 0.03, green: 0.23, blue: 0.21)][index]))
            }
        }
        .background(LinearGradient(colors: [Palette.forest, .mint.opacity(0.8)], startPoint: .leading, endPoint: .trailing))
        .overlay(LinearGradient(stops: [.init(color: Color(red: 0.03, green: 0.22, blue: 0.2), location: 0),
                                        .init(color: Palette.forest.opacity(0.85), location: 0.35),
                                        .init(color: .clear, location: 0.62)], startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true)
    }
}

struct Metric: View {
    let title: String
    let icon: String
    let percent: Double?
    let detail: String
    let color: Color

    var body: some View {
        Panel {
            VStack(spacing: 14) {
                Label(title, systemImage: icon).font(.headline)
                ZStack {
                    Circle().stroke(color.opacity(0.14), lineWidth: 9)
                    Circle().trim(from: 0, to: min(1, max(0, (percent ?? 0) / 100)))
                        .stroke(color.gradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.45), value: percent)
                    Text(displayPercent(percent)).font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.75)
                }
                .frame(width: 100, height: 100)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

struct MenuPanel: View {
    @ObservedObject var monitor: MenuMonitor
    let open: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "leaf.fill").foregroundStyle(Palette.teal)
                Text("Clareira").font(.headline)
                Spacer()
                if let date = monitor.updated {
                    Text(date.formatted(date: .omitted, time: .standard))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Button("Fechar", systemImage: "xmark.circle.fill", action: close)
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 16).frame(height: 38)
            ScrollView {
                VStack(spacing: 9) {
                    if let error = monitor.error {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                    if let current = monitor.current {
                        header(current.status)
                        metrics(current)
                        power(current.status)
                        processes(current.status)
                        HStack {
                            activity("video", "Câmera", current.camera)
                            Spacer()
                            activity("mic", "Microfone", current.microphone)
                            Spacer()
                            Label(current.screenOn ? "Tela ligada" : "Tela apagada", systemImage: "display")
                        }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 6)
                    } else if monitor.error == nil {
                        ProgressView("Consultando o Mac…").padding()
                    }
                }.padding(.horizontal, 12).padding(.bottom, 8)
            }
            Divider()
            HStack {
                Button("Abrir Clareira", systemImage: "macwindow", action: open)
                    .buttonStyle(.plain).foregroundStyle(Palette.teal)
                Spacer()
                Button("Sair do Clareira", systemImage: "power") { NSApp.terminate(nil) }
                    .labelStyle(.iconOnly).buttonStyle(.plain).help("Sair do Clareira")
            }.padding(.horizontal, 16).frame(height: 38)
        }
        .background(.regularMaterial)
    }

    private func activity(_ icon: String, _ title: String, _ active: Bool?) -> some View {
        Label(active.map { $0 ? "Em uso" : "Sem uso" } ?? "—", systemImage: icon)
            .foregroundStyle(active == true ? Color.orange : Color.secondary)
            .help(title + " padrão")
            .accessibilityLabel(title + (active.map { $0 ? " em uso" : " sem uso" } ?? " sem leitura"))
    }

    private func header(_ status: SystemSnapshot) -> some View {
        let ram = status.memory?.total.map { "\($0 / 1_073_741_824) GB" }
        let machine = [status.hardware?.cpuModel, ram, status.hardware?.osVersion].compactMap { $0 }.joined(separator: "  ·  ")
        return HStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.22), lineWidth: 4)
                if let score = status.healthScore {
                    Circle().trim(from: 0, to: Double(score) / 100)
                        .stroke(.mint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(score)").font(.system(size: 20, weight: .bold, design: .rounded))
                } else { Text("—") }
            }.frame(width: 52, height: 52).accessibilityLabel("Índice de saúde").accessibilityValue(status.healthScore.map { "\($0) de 100" } ?? "Sem leitura")
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(status.hardware?.model ?? "Este Mac").font(.headline)
                    if status.healthScoreMsg?.lowercased() == "excellent" {
                        Text("Excelente").font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.black.opacity(0.32), in: Capsule())
                    }
                }
                Text(machine).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                if let uptime = status.uptime { Text("Ligado há " + uptime).font(.caption) }
            }
            Spacer()
        }
        .foregroundStyle(.white).padding(13)
        .background { Landscape().overlay(LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.52), .clear], startPoint: .leading, endPoint: .trailing)) }.clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "pt_BR")))
    }

    private func temp(_ value: Double?) -> String {
        guard let value, value > 0 else { return "" }
        return "\(number(value)) °C"
    }

    private func rate(_ value: Double) -> String {
        displayBytes(Int64(max(0, value) * 1_048_576)) + "/s"
    }

    private func metrics(_ reading: MenuReading) -> some View {
        let status = reading.status
        let disk = status.disks?.first { $0.mount == "/" }
        let samples = monitor.samples
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                tile("CPU", "cpu", displayPercent(status.cpu?.usage), temp(reading.cpuTemperature ?? status.thermal?.cpuTemp),
                     status.cpu?.load1.map { "Carga média " + number($0) } ?? "Processador",
                     .teal, samples.compactMap { $0.status.cpu?.usage })
                tile("GPU", "display", displayPercent(reading.gpu), temp(status.thermal?.gpuTemp),
                     status.gpu?.first?.coreCount.map { "\($0) núcleos" } ?? "Gráficos",
                     .orange, samples.compactMap(\.gpu))
            }
            HStack(spacing: 8) {
                tile("Memória", "memorychip", displayPercent(status.memory?.usedPercent), "",
                     memoryUsage(status.memory), .indigo,
                     samples.compactMap { $0.status.memory?.usedPercent })
                tile("Disco", "internaldrive", displayPercent(disk?.usedPercent), "",
                     usage(disk?.used, disk?.total), .blue, [], progress: disk?.usedPercent)
            }
            HStack(spacing: 8) {
                tile("Rede", "network", reading.interface == nil ? "—" : rate(reading.received + reading.sent),
                     reading.interface ?? "", "↓ \(rate(reading.received))   ↑ \(rate(reading.sent))",
                     .cyan, samples.map { $0.received + $0.sent }, variable: true)
                FanCard(control: monitor.fanControl, reading: reading)
            }
            if let warning = monitor.fanControl.message {
                Text(warning).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func memoryUsage(_ memory: SystemSnapshot.Memory?) -> String {
        guard let used = memory?.used, let total = memory?.total, total > 0 else { return "Sem leitura" }
        return "\(number(Double(used) / 1_073_741_824)) GB de \(total / 1_073_741_824) GB"
    }

    private func usage(_ used: Int64?, _ total: Int64?) -> String {
        guard let used, let total, total > 0 else { return "Sem leitura" }
        return "\(displayBytes(used)) de \(displayBytes(total))"
    }

    private func tile(_ title: String, _ icon: String, _ value: String, _ extra: String,
                      _ detail: String, _ color: Color, _ values: [Double],
                      variable: Bool = false, progress: Double? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: icon).font(.caption.weight(.semibold))
                Spacer(minLength: 1)
                Text(extra).font(.caption2).foregroundStyle(.secondary)
            }
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded))
            Group {
                if let progress {
                    ProgressView(value: max(0, min(100, progress)), total: 100).tint(color)
                } else if values.isEmpty {
                    Text(value == "—" ? "Sem leitura" : "Coletando…").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Sparkline(values: values, color: color, variable: variable)
                }
            }.frame(height: 16)
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.76)
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private func power(_ status: SystemSnapshot) -> some View {
        if let battery = status.batteries?.first {
            let state = switch battery.status {
            case "charged": "Carregada"
            case "charging": "Carregando"
            case "discharging": "Em uso"
            default: "Bateria"
            }
            HStack(spacing: 10) {
                Image(systemName: "battery.100").font(.title2).foregroundStyle(Palette.teal)
                VStack(alignment: .leading, spacing: 3) {
                    Text(displayPercent(battery.percent) + " · " + state).font(.headline)
                    Text("Saúde " + displayPercent(battery.capacity)).font(.caption)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(temp(status.thermal?.batteryTemp))
                    if let cycles = battery.cycleCount { Text("\(cycles) ciclos") }
                }.font(.caption).foregroundStyle(.secondary)
            }.padding(11).background(Palette.teal.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func processes(_ status: SystemSnapshot) -> some View {
        let sorted = (status.topProcesses ?? []).sorted {
            monitor.byMemory ? ($0.memoryBytes ?? 0) > ($1.memoryBytes ?? 0) : ($0.cpu ?? 0) > ($1.cpu ?? 0)
        }
        return VStack(spacing: 7) {
            HStack {
                Text(status.processStale == true ? "Últimos processos" : "Processos").fontWeight(.semibold)
                Spacer()
                Button(monitor.byMemory ? "Memória ↓" : "Memória") { monitor.byMemory = true }
                Button(monitor.byMemory ? "CPU" : "CPU ↓") { monitor.byMemory = false }.frame(width: 54, alignment: .trailing)
            }.buttonStyle(.plain).foregroundStyle(Palette.teal)
            if sorted.isEmpty { Text("Aguardando dados dos processos…").foregroundStyle(.secondary) }
            ForEach(sorted.prefix(5)) { process in
                HStack {
                    Text(process.name).lineLimit(1).truncationMode(.middle).help("\(process.name) • PID \(process.pid)")
                    Spacer()
                    Text(process.memoryBytes.map(displayBytes) ?? "—").foregroundStyle(.secondary)
                    Text(displayPercent(process.cpu)).frame(width: 54, alignment: .trailing)
                }.monospacedDigit()
            }
        }
        .font(.caption).padding(11)
        .background(Palette.panel.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct Sparkline: View {
    let values: [Double]
    let color: Color
    let variable: Bool

    var body: some View {
        Canvas { context, size in
            let ceiling = variable ? max(0.001, values.max() ?? 0) : 100
            var path = Path()
            for (index, value) in values.enumerated() {
                let x = size.width * Double(index) / Double(max(1, values.count - 1))
                let y = 1 + (size.height - 2) * (1 - min(1, max(0, value / ceiling)))
                let point = CGPoint(x: x, y: y)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                if index == values.count - 1 {
                    context.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(color))
                }
            }
            context.stroke(path, with: .color(color), lineWidth: 1.6)
        }.accessibilityHidden(true)
    }
}

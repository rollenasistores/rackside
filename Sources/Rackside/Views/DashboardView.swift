import RacksideCore
import Charts
import SwiftUI

struct DashboardView: View {
    let session: ServerSession

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 14)]

    var body: some View {
        if let sample = session.latest {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header(sample)

                    LazyVGrid(columns: columns, spacing: 14) {
                        cpuCard(sample)
                        memoryCard(sample)
                        networkCard
                        systemCard(sample)
                    }

                    disksCard(sample)

                    if let error = session.statsError {
                        Label("Stats are not updating: \(error)", systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
        } else if let error = session.statsError {
            ContentUnavailableView(
                "No stats available",
                systemImage: "chart.xyaxis.line",
                description: Text(error)
            )
        } else {
            ProgressView("Reading system stats…")
        }
    }

    private func header(_ sample: StatsSample) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(.green).frame(width: 9, height: 9)
                    .accessibilityLabel("Connected")
                Text(sample.hostname.isEmpty ? session.server.host : sample.hostname)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
            }
            HStack(spacing: 6) {
                if !sample.os.isEmpty { Chip(text: sample.os, systemImage: "shippingbox") }
                Chip(text: "Up \(Format.uptime(sample.uptimeSeconds))", systemImage: "clock")
                Chip(text: "\(sample.cpuCount) \(sample.cpuCount == 1 ? "core" : "cores")", systemImage: "cpu")
                Chip(text: Format.bytes(sample.memoryTotalBytes), systemImage: "memorychip")
            }
        }
        .padding(.bottom, 2)
    }

    private func cpuCard(_ sample: StatsSample) -> some View {
        let load = sample.load.map { String(format: "%.2f", $0) }.joined(separator: "  ")
        return StatCard(
            title: "CPU",
            value: session.cpuPercent.map(Format.percent) ?? "—",
            detail: "load \(load)",
            symbol: "cpu",
            fraction: session.cpuPercent.map { $0 / 100 }
        ) {
            PercentChart(points: session.history, value: \.cpuPercent, label: "CPU")
        }
    }

    private func memoryCard(_ sample: StatsSample) -> some View {
        var detail = "\(Format.bytes(sample.memoryUsedBytes)) of \(Format.bytes(sample.memoryTotalBytes))"
        if sample.swapTotalBytes > 0 {
            detail += "  ·  swap \(Format.bytes(sample.swapUsedBytes)) of \(Format.bytes(sample.swapTotalBytes))"
        }
        return StatCard(
            title: "Memory",
            value: Format.percent(sample.memoryUsedFraction * 100),
            detail: detail,
            symbol: "memorychip",
            fraction: sample.memoryUsedFraction
        ) {
            PercentChart(points: session.history, value: \.memoryPercent, label: "Memory")
        }
    }

    private var networkCard: some View {
        let last = session.history.last
        return StatCard(
            title: "Network",
            value: last.map { "↓ \(Format.rate($0.receivedPerSecond))" } ?? "—",
            detail: last.map { "↑ \(Format.rate($0.sentPerSecond))" } ?? "Measuring…",
            symbol: "network"
        ) {
            Chart(session.history) { point in
                LineMark(
                    x: .value("Time", point.date),
                    y: .value("Bytes per second", point.receivedPerSecond),
                    series: .value("Direction", "Received")
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(by: .value("Direction", "Received"))
                LineMark(
                    x: .value("Time", point.date),
                    y: .value("Bytes per second", point.sentPerSecond),
                    series: .value("Direction", "Sent")
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(by: .value("Direction", "Sent"))
            }
            .chartForegroundStyleScale(["Received": Color.brand, "Sent": Color.orange])
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let bytes = value.as(Double.self) { Text(Format.rate(bytes)) }
                    }
                }
            }
            .chartLegend(position: .bottom, alignment: .leading)
        }
    }

    /// The facts that do not need a chart.
    private func systemCard(_ sample: StatsSample) -> some View {
        let rows: [(String, String)] = [
            ("System", sample.os.isEmpty ? "Linux" : sample.os),
            ("Kernel", sample.kernel.isEmpty ? "—" : sample.kernel),
            ("Uptime", Format.uptime(sample.uptimeSeconds)),
            ("Load average", sample.load.map { String(format: "%.2f", $0) }.joined(separator: "   ")),
            ("Swap", sample.swapTotalBytes > 0
                ? "\(Format.bytes(sample.swapUsedBytes)) of \(Format.bytes(sample.swapTotalBytes))" : "None"),
            ("Address", session.server.address),
        ]
        return Panel {
            VStack(alignment: .leading, spacing: 0) {
                Label("System", systemImage: "info.circle")
                    .font(.headline)
                    .padding(.bottom, 8)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.0).foregroundStyle(.secondary)
                        Spacer(minLength: 12)
                        Text(row.1)
                            .monospacedDigit()
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .help(row.1)
                    }
                    .font(.callout)
                    .padding(.vertical, 7)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func disksCard(_ sample: StatsSample) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                Label("Disks", systemImage: "internaldrive").font(.headline)
                if sample.disks.isEmpty {
                    Text("No mounted filesystems were reported.").foregroundStyle(.secondary)
                }
                ForEach(sample.disks) { disk in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(disk.mountPoint).font(.body.monospaced().weight(.medium))
                            Text(disk.filesystem).font(.callout).foregroundStyle(.tertiary).lineLimit(1)
                            Spacer()
                            Text("\(Format.bytes(disk.availableBytes)) free of \(Format.bytes(disk.totalBytes))")
                                .font(.callout)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(Format.percent(disk.usedFraction * 100))
                                .font(.callout.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.level(disk.usedFraction))
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                        Meter(fraction: disk.usedFraction, height: 7)
                            .accessibilityLabel("\(disk.mountPoint) \(Format.percent(disk.usedFraction * 100)) used")
                    }
                }
            }
        }
    }
}

private struct StatCard<Chart: View>: View {
    let title: String
    let value: String
    let detail: String
    var symbol = "chart.xyaxis.line"
    /// When given, a gauge under the value, coloured by how full it is.
    var fraction: Double?
    @ViewBuilder let chart: Chart

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol).font(.headline)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(value)
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let fraction { Meter(fraction: fraction).padding(.top, 2) }
                chart
                    .frame(height: 118)
                    .padding(.top, 8)
            }
        }
    }
}

private struct PercentChart: View {
    let points: [StatsPoint]
    let value: KeyPath<StatsPoint, Double>
    let label: String

    var body: some View {
        Chart(points) { point in
            AreaMark(x: .value("Time", point.date), y: .value(label, point[keyPath: value]))
                .interpolationMethod(.monotone)
                .foregroundStyle(.linearGradient(
                    colors: [Color.brand.opacity(0.32), Color.brand.opacity(0.02)], startPoint: .top, endPoint: .bottom
                ))
            LineMark(x: .value("Time", point.date), y: .value(label, point[keyPath: value]))
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .foregroundStyle(Color.brand)
        }
        .chartYScale(domain: 0...100)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let percent = value.as(Int.self) { Text("\(percent)%") }
                }
            }
        }
    }
}

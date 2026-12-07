import RacksideCore
import Charts
import SwiftUI

struct DashboardView: View {
    let session: ServerSession

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16)]

    var body: some View {
        if let sample = session.latest {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(sample)

                    LazyVGrid(columns: columns, spacing: 16) {
                        cpuCard(sample)
                        memoryCard(sample)
                        networkCard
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
        VStack(alignment: .leading, spacing: 4) {
            Text(sample.hostname.isEmpty ? session.server.host : sample.hostname)
                .font(.title2.weight(.semibold))
            Text([sample.os, sample.kernel.isEmpty ? "" : "Linux \(sample.kernel)", "Up \(Format.uptime(sample.uptimeSeconds))"]
                .filter { !$0.isEmpty }
                .joined(separator: "  ·  "))
                .foregroundStyle(.secondary)
        }
    }

    private func cpuCard(_ sample: StatsSample) -> some View {
        let load = sample.load.map { String(format: "%.2f", $0) }.joined(separator: "  ")
        return StatCard(
            title: "CPU",
            value: session.cpuPercent.map(Format.percent) ?? "—",
            detail: "\(sample.cpuCount) \(sample.cpuCount == 1 ? "core" : "cores")  ·  load \(load)"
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
            detail: detail
        ) {
            PercentChart(points: session.history, value: \.memoryPercent, label: "Memory")
        }
    }

    private var networkCard: some View {
        let last = session.history.last
        return StatCard(
            title: "Network",
            value: last.map { "↓ \(Format.rate($0.receivedPerSecond))" } ?? "—",
            detail: last.map { "↑ \(Format.rate($0.sentPerSecond))" } ?? "Measuring…"
        ) {
            Chart(session.history) { point in
                LineMark(
                    x: .value("Time", point.date),
                    y: .value("Bytes per second", point.receivedPerSecond),
                    series: .value("Direction", "Received")
                )
                .foregroundStyle(by: .value("Direction", "Received"))
                LineMark(
                    x: .value("Time", point.date),
                    y: .value("Bytes per second", point.sentPerSecond),
                    series: .value("Direction", "Sent")
                )
                .foregroundStyle(by: .value("Direction", "Sent"))
            }
            .chartForegroundStyleScale(["Received": Color.blue, "Sent": Color.orange])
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

    private func disksCard(_ sample: StatsSample) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Disks").font(.headline)
            if sample.disks.isEmpty {
                Text("No mounted filesystems were reported.").foregroundStyle(.secondary)
            }
            ForEach(sample.disks) { disk in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(disk.mountPoint).font(.body.monospaced())
                        Text(disk.filesystem).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text("\(Format.bytes(disk.usedBytes)) of \(Format.bytes(disk.totalBytes))  ·  \(Format.bytes(disk.availableBytes)) free")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: disk.usedFraction)
                        .tint(disk.usedFraction > 0.9 ? .red : disk.usedFraction > 0.75 ? .orange : .accentColor)
                        .accessibilityLabel("\(disk.mountPoint) \(Format.percent(disk.usedFraction * 100)) used")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct StatCard<Chart: View>: View {
    let title: String
    let value: String
    let detail: String
    @ViewBuilder let chart: Chart

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(value)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            chart
                .frame(height: 120)
                .padding(.top, 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct PercentChart: View {
    let points: [StatsPoint]
    let value: KeyPath<StatsPoint, Double>
    let label: String

    var body: some View {
        Chart(points) { point in
            AreaMark(x: .value("Time", point.date), y: .value(label, point[keyPath: value]))
                .foregroundStyle(.tint.opacity(0.18))
            LineMark(x: .value("Time", point.date), y: .value(label, point[keyPath: value]))
                .foregroundStyle(.tint)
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

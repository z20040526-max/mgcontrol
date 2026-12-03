import Foundation
import SwiftUI

struct HomeView: View {
    @Environment(VehicleStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    vehicleCard

                    if let status = store.status {
                        batteryCard(status)
                        quickActions(status)
                        alertsCard
                    } else {
                        loadingCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Color.mgBackground.ignoresSafeArea())
            .navigationTitle("首页")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .tint(.mgInk)
                }
            }
            .refreshable {
                await store.refresh()
            }
            .task {
                if store.status == nil {
                    await store.loadAll()
                }
            }
        }
    }

    private var vehicleCard: some View {
        ZStack(alignment: .center) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.mgInk, Color(red: 0.26, green: 0.07, blue: 0.11)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(Color.mgGreen)
                            .frame(width: 8, height: 8)
                        Text("车辆在线")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }

                    Text(store.vehicle?.name ?? "我的 MG4")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)

                    Text(store.vehicle?.model ?? "MG4 EV")
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.55))

                    Text(store.vehicle?.plateNumber ?? "—")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }

                Spacer(minLength: 8)

                Image(systemName: "car.side.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .offset(x: -4, y: 6)
            }
            .padding(20)
        }
        .frame(height: 178)
        .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 8)
    }

    private func batteryCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            HStack(spacing: 20) {
                BatteryRing(level: status.batteryLevel)

                VStack(spacing: 13) {
                    statLine(title: "续航里程", value: "\(status.rangeKm) km")
                    statLine(title: "充电状态", value: status.isCharging ? "充电中" : "未充电")
                    statLine(
                        title: "车门",
                        value: status.isLocked ? "已上锁" : "已解锁",
                        valueColor: status.isLocked ? .mgInk : .mgRed
                    )
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.caption2)
                        Text("更新于 " + status.lastUpdated.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                    }
                    .foregroundStyle(Color.mgGray)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func statLine(title: String, value: String, valueColor: Color = .mgInk) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(Color.mgGray)
            Spacer(minLength: 10)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
        }
    }

    private func quickActions(_ status: VehicleStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快捷控制")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.mgGray)
                .padding(.leading, 4)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                QuickActionButton(
                    title: "车门",
                    subtitle: status.isLocked ? "已上锁" : "已解锁",
                    systemImage: status.isLocked ? "lock.fill" : "lock.open.fill",
                    isActive: !status.isLocked,
                    isLoading: store.busyTag == .lock
                ) {
                    Task { await store.toggleLock() }
                }

                QuickActionButton(
                    title: "远程启动",
                    subtitle: status.isPoweredOn ? "已启动" : "已熄火",
                    systemImage: "power",
                    isActive: status.isPoweredOn,
                    isLoading: store.busyTag == .power
                ) {
                    Task { await store.togglePower() }
                }

                QuickActionButton(
                    title: "空调",
                    subtitle: status.climateOn ? "\(Int(status.targetTemperature))°C" : "已关闭",
                    systemImage: "snowflake",
                    isActive: status.climateOn,
                    isLoading: store.busyTag == .climate
                ) {
                    Task { await store.toggleClimate() }
                }

                QuickActionButton(
                    title: "车窗",
                    subtitle: status.windowSummary,
                    systemImage: "rectangle.split.3x1",
                    isActive: status.openWindowCount > 0,
                    isLoading: store.busyTag == .windows
                ) {
                    Task { await store.toggleWindows() }
                }

                QuickActionButton(
                    title: "后备箱",
                    subtitle: status.trunkOpen ? "已打开" : "已关闭",
                    systemImage: "shippingbox.fill",
                    isActive: status.trunkOpen,
                    isLoading: store.busyTag == .trunk
                ) {
                    Task { await store.toggleTrunk() }
                }

                QuickActionButton(
                    title: "鸣笛寻车",
                    subtitle: "播放提示音",
                    systemImage: "speaker.wave.3.fill",
                    isActive: false,
                    isLoading: store.busyTag == .horn
                ) {
                    Task { await store.horn() }
                }
            }
        }
    }

    private var alertsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("异常提醒")
                        .font(.headline)
                        .foregroundStyle(Color.mgInk)

                    if store.unreadAlertCount > 0 {
                        Text("\(store.unreadAlertCount)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.mgRed))
                    }

                    Spacer()

                    if store.unreadAlertCount > 0 {
                        Button("全部已读") {
                            Task { await store.markAlertsRead() }
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.mgRed)
                    }
                }

                if store.alerts.isEmpty {
                    Text("暂无异常，车辆状态良好")
                        .font(.footnote)
                        .foregroundStyle(Color.mgGray)
                } else {
                    ForEach(Array(store.alerts.prefix(2))) { alert in
                        AlertRow(alert: alert)
                    }
                }
            }
        }
    }

    private var loadingCard: some View {
        CardContainer {
            HStack(spacing: 12) {
                ProgressView()
                Text("正在连接车辆…")
                    .font(.footnote)
                    .foregroundStyle(Color.mgGray)
                Spacer()
            }
        }
    }
}

import Foundation
import SwiftUI

struct HomeView: View {
    @Environment(VehicleStore.self) private var store
    @State private var showLockConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    vehicleCard
                    if let status = store.status {
                        batteryCard(status)
                        if hasQuickActions { quickActions(status) }
                        if store.capabilities.alerts { alertsCard }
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
                    Button { Task { await store.refresh() } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 15, weight: .semibold))
                    }
                    .tint(.mgInk)
                    .disabled(store.isRefreshing)
                }
            }
            .refreshable { await store.refresh() }
            .task {
                if store.status == nil { await store.loadAll() }
            }
        }
    }

    private var vehicleCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.mgInk, Color(red: 0.26, green: 0.07, blue: 0.11)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            HStack {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(store.vehicle?.isOnline == false ? Color.mgGray : Color.mgGreen)
                            .frame(width: 8, height: 8)
                        Text(store.vehicle?.isOnline.map { $0 ? "车辆在线" : "车辆离线" } ?? "在线状态未知")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    Text(store.vehicle?.name ?? "我的车辆")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text(store.vehicle?.model ?? "车型未知")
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
                vehicleArtwork
            }
            .padding(20)
        }
        .frame(height: 178)
        .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 8)
    }

    @ViewBuilder
    private var vehicleArtwork: some View {
        if let url = store.vehicle?.imageURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit().frame(width: 130, height: 90)
                default:
                    carSymbol
                }
            }
        } else {
            carSymbol
        }
    }

    private var carSymbol: some View {
        Image(systemName: "car.side.fill")
            .font(.system(size: 52))
            .foregroundStyle(Color.white.opacity(0.9))
            .offset(x: -4, y: 6)
    }

    private func batteryCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            HStack(spacing: 20) {
                if let level = status.batteryLevel {
                    BatteryRing(level: level)
                } else {
                    ZStack {
                        Circle().stroke(Color.mgDivider, lineWidth: 12)
                        Text("电量未知").font(.caption).foregroundStyle(Color.mgGray)
                    }
                    .frame(width: 120, height: 120)
                }
                VStack(spacing: 13) {
                    statLine(title: "续航里程", value: status.rangeKm.map { "\($0) km" } ?? "未知")
                    statLine(title: "充电状态", value: status.isCharging.map { $0 ? "充电中" : "未充电" } ?? "未知")
                    statLine(
                        title: "车门",
                        value: status.isLocked.map { $0 ? "已上锁" : "已解锁" } ?? "未知",
                        valueColor: status.isLocked == false ? .mgRed : .mgInk
                    )
                    HStack(spacing: 5) {
                        Image(systemName: "clock").font(.caption2)
                        Text(status.lastUpdated.map { "更新于 " + $0.formatted(date: .omitted, time: .shortened) } ?? "更新时间未知")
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
            Text(title).font(.caption).foregroundStyle(Color.mgGray)
            Spacer(minLength: 10)
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(valueColor)
        }
    }

    private var hasQuickActions: Bool {
        store.capabilities.lock || store.capabilities.power || store.capabilities.climate ||
            store.capabilities.windows || store.capabilities.trunk || store.capabilities.hornAndFlash
    }

    private func quickActions(_ status: VehicleStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快捷控制")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.mgGray)
                .padding(.leading, 4)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                if store.capabilities.lock {
                    QuickActionButton(
                        title: "车门",
                        subtitle: status.isLocked.map { $0 ? "已上锁" : "已解锁" } ?? "状态未知",
                        systemImage: status.isLocked == false ? "lock.open.fill" : "lock.fill",
                        isActive: status.isLocked == false,
                        isLoading: store.busyTag == .lock
                    ) {
                        showLockConfirm = true
                    }
                    .disabled(status.isLocked == nil || store.isSending)
                    .alert(status.isLocked == true ? "确认解锁车门？" : "确认锁闭车门？", isPresented: $showLockConfirm) {
                        Button(status.isLocked == true ? "解锁" : "锁车", role: .destructive) {
                            Task { await store.toggleLock() }
                        }
                        Button("取消", role: .cancel) {}
                    }
                }
                if store.capabilities.power {
                    QuickActionButton(
                        title: "远程启动",
                        subtitle: status.isPoweredOn.map { $0 ? "已启动" : "已熄火" } ?? "状态未知",
                        systemImage: "power",
                        isActive: status.isPoweredOn == true,
                        isLoading: store.busyTag == .power
                    ) { Task { await store.togglePower() } }
                }
                if store.capabilities.climate {
                    QuickActionButton(
                        title: "空调",
                        subtitle: status.climateOn == true ? (status.targetTemperature.map { "\(Int($0))°C" } ?? "已开启") : "已关闭",
                        systemImage: "snowflake",
                        isActive: status.climateOn == true,
                        isLoading: store.busyTag == .climate
                    ) { Task { await store.toggleClimate() } }
                }
                if store.capabilities.windows {
                    QuickActionButton(
                        title: "车窗",
                        subtitle: status.windowSummary,
                        systemImage: "rectangle.split.3x1",
                        isActive: (status.openWindowCount ?? 0) > 0,
                        isLoading: store.busyTag == .windows
                    ) { Task { await store.toggleWindows() } }
                }
                if store.capabilities.trunk {
                    QuickActionButton(
                        title: "后备箱",
                        subtitle: status.trunkOpen.map { $0 ? "已打开" : "已关闭" } ?? "状态未知",
                        systemImage: "shippingbox.fill",
                        isActive: status.trunkOpen == true,
                        isLoading: store.busyTag == .trunk
                    ) { Task { await store.toggleTrunk() } }
                }
                if store.capabilities.hornAndFlash {
                    QuickActionButton(
                        title: "鸣笛寻车",
                        subtitle: "播放提示音",
                        systemImage: "speaker.wave.3.fill",
                        isLoading: store.busyTag == .horn
                    ) { Task { await store.horn() } }
                }
            }
        }
    }

    private var alertsCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(store.mode == .online ? "哨兵模式告警" : "异常提醒")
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
                    if store.unreadAlertCount > 0 && store.capabilities.alertRead {
                        Button("全部已读") { Task { await store.markAlertsRead() } }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.mgRed)
                    }
                }
                if store.alerts.isEmpty {
                    Text(store.mode == .online ? "暂无哨兵模式告警" : "暂无异常，车辆状态良好")
                        .font(.footnote)
                        .foregroundStyle(Color.mgGray)
                } else {
                    ForEach(Array(store.alerts.prefix(2))) { AlertRow(alert: $0) }
                }
            }
        }
    }

    private var loadingCard: some View {
        CardContainer {
            HStack(spacing: 12) {
                ProgressView()
                Text("正在连接车辆…").font(.footnote).foregroundStyle(Color.mgGray)
                Spacer()
            }
        }
    }
}

import Foundation
import SwiftUI

struct VehicleStatusView: View {
    @Environment(VehicleStore.self) private var store
    @State private var showLogoutConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let status = store.status {
                    VStack(spacing: 16) {
                        overviewCard(status)
                        tireCard(status)
                        bodyStateCard(status)
                        if store.mode == .online { onlineFeatureCard(status) }
                        if store.capabilities.alerts { alertsCard }
                        accountCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                } else {
                    ProgressView().padding(.top, 120)
                }
            }
            .background(Color.mgBackground.ignoresSafeArea())
            .navigationTitle("车辆")
            .refreshable { await store.refresh() }
        }
    }

    private func overviewCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("车辆概况").font(.headline).foregroundStyle(Color.mgInk)
                    Spacer()
                    Text(status.lastUpdated.map { "更新于 " + $0.formatted(date: .omitted, time: .shortened) } ?? "更新时间未知")
                        .font(.caption2)
                        .foregroundStyle(Color.mgGray)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    metricTile(title: "剩余电量", value: status.batteryLevel.map { "\($0)%" } ?? "未知", icon: "bolt.fill", color: .mgGreen)
                    metricTile(title: "续航里程", value: status.rangeKm.map { "\($0) km" } ?? "未知", icon: "road.lanes", color: .mgRed)
                    metricTile(title: "总里程", value: status.odometerKm.map { "\($0) km" } ?? "未知", icon: "gauge.with.dots.needle.50percent", color: .mgInk)
                    metricTile(title: "12V 电池", value: status.twelveVolt.map { String(format: "%.1f V", $0) } ?? "未知", icon: "battery.75percent", color: .mgInk)
                }
            }
        }
    }

    private func metricTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.caption).foregroundStyle(color)
                Text(title).font(.caption2).foregroundStyle(Color.mgGray)
            }
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Color.mgInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgBackground))
    }

    private func tireCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("胎压").font(.headline).foregroundStyle(Color.mgInk)
                    Spacer()
                    Text("标准 2.4 bar").font(.caption2).foregroundStyle(Color.mgGray)
                }
                if status.tirePressures.isEmpty {
                    Text("暂无胎压数据").font(.footnote).foregroundStyle(Color.mgGray)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(status.tirePressures) { tire in
                            HStack {
                                Text(tire.position.rawValue).font(.caption).foregroundStyle(Color.mgGray)
                                Spacer()
                                Text(String(format: "%.1f bar", tire.bar))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(tire.isAbnormal ? Color.mgRed : Color.mgInk)
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(tire.isAbnormal ? Color.mgRed.opacity(0.08) : Color.mgBackground)
                            )
                        }
                    }
                }
            }
        }
    }

    private func bodyStateCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(spacing: 12) {
                stateRow(
                    icon: status.isLocked == false ? "lock.open.fill" : "lock.fill",
                    title: "车锁",
                    value: status.isLocked.map { $0 ? "已上锁" : "已解锁" } ?? "未知",
                    normal: status.isLocked
                )
                Divider().overlay(Color.mgDivider)
                stateRow(
                    icon: "rectangle.split.3x1",
                    title: "车窗",
                    value: status.windowSummary,
                    normal: status.openWindowCount.map { $0 == 0 }
                )
                Divider().overlay(Color.mgDivider)
                stateRow(
                    icon: "shippingbox.fill",
                    title: "后备箱",
                    value: status.trunkOpen.map { $0 ? "已打开" : "已关闭" } ?? "未知",
                    normal: status.trunkOpen.map { !$0 }
                )
            }
        }
    }

    private func onlineFeatureCard(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                Text("在线车辆服务").font(.headline).foregroundStyle(Color.mgInk)
                stateRow(
                    icon: "powerplug.fill",
                    title: "保持上电",
                    value: status.powerKeepOnRunning.map { $0 ? "运行中" : "未运行" } ?? "未知",
                    normal: status.powerKeepOnRunning == nil ? nil : true
                )
                stateRow(
                    icon: "pawprint.fill",
                    title: "宠物模式",
                    value: status.petModeRunning.map { $0 ? "运行中" : "未运行" } ?? "未知",
                    normal: status.petModeRunning.map { !$0 }
                )
                stateRow(
                    icon: "eye.fill",
                    title: "哨兵模式",
                    value: status.sentryModeStatus.map { "状态 \($0) / 活跃 \(status.sentryModeActiveStatus.map { String($0) } ?? "未知")" } ?? "未知",
                    normal: nil
                )
                if let ota = status.ota {
                    Divider().overlay(Color.mgDivider)
                    stateRow(icon: "arrow.down.app.fill", title: "当前固件", value: ota.currentVersion ?? "未知", normal: nil)
                    if let target = ota.targetVersion {
                        stateRow(icon: "arrow.triangle.2.circlepath", title: "目标固件", value: target, normal: nil)
                    }
                    if let task = ota.taskStatus {
                        stateRow(icon: "list.number", title: "OTA 任务", value: "状态码 \(task)", normal: nil)
                    }
                    if let url = ota.releaseNotesURL {
                        Link("查看更新说明", destination: url).font(.footnote).foregroundStyle(Color.mgRed)
                    }
                }
                if !status.privileges.isEmpty {
                    Divider().overlay(Color.mgDivider)
                    Text("车辆权限").font(.subheadline.weight(.semibold)).foregroundStyle(Color.mgInk)
                    ForEach(status.privileges.prefix(8)) { privilege in
                        HStack {
                            Text(privilege.name).font(.caption).foregroundStyle(Color.mgInk)
                            Spacer()
                            Text(privilege.mobileAvailable.map { $0 ? "手机可用" : "手机不可用" } ?? "可用性未知")
                                .font(.caption2)
                                .foregroundStyle(Color.mgGray)
                        }
                    }
                }
            }
        }
    }

    private func stateRow(icon: String, title: String, value: String, normal: Bool?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(normal == false ? Color.mgRed : Color.mgGray)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.mgBackground))
            Text(title).font(.subheadline).foregroundStyle(Color.mgInk)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(normal == false ? Color.mgRed : Color.mgGray)
                .multilineTextAlignment(.trailing)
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
                        Text("\(store.unreadAlertCount) 条未读").font(.caption2.weight(.semibold)).foregroundStyle(Color.mgRed)
                    }
                    Spacer()
                    if store.unreadAlertCount > 0 && store.capabilities.alertRead {
                        Button("全部已读") { Task { await store.markAlertsRead() } }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.mgRed)
                    }
                }
                if store.alerts.isEmpty {
                    Text(store.mode == .online ? "暂无哨兵模式告警" : "暂无异常提醒")
                        .font(.footnote)
                        .foregroundStyle(Color.mgGray)
                } else {
                    ForEach(store.alerts) { alert in
                        AlertRow(alert: alert)
                        if alert.id != store.alerts.last?.id { Divider().overlay(Color.mgDivider) }
                    }
                }
            }
        }
    }

    private var accountCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.mgGray)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MG 车主").font(.body.weight(.semibold)).foregroundStyle(Color.mgInk)
                        Text(store.mode == .demo ? "演示账号" : (store.maskedPhone.isEmpty ? "已登录本人账号" : store.maskedPhone))
                            .font(.caption)
                            .foregroundStyle(Color.mgGray)
                    }
                    Spacer()
                }
                Divider().overlay(Color.mgDivider)
                Button(role: .destructive) { showLogoutConfirm = true } label: {
                    Text("退出登录")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .foregroundStyle(Color.mgRed)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.mgRed.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
        .alert("退出登录？", isPresented: $showLogoutConfirm) {
            Button("退出", role: .destructive) { store.logout() }
            Button("取消", role: .cancel) {}
        } message: {
            Text(store.mode == .online ? "退出会清除本机保存的 Token 和设备会话。" : "退出后返回独立演示入口。")
        }
    }
}

import SwiftUI

struct ControlView: View {
    @Environment(VehicleStore.self) private var store
    @State private var showLockConfirm = false
    @State private var showPowerConfirm = false
    @State private var temperatureDraft: Double?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let status = store.status {
                    VStack(spacing: 16) {
                        if store.capabilities.lock { lockSection(status) }
                        if store.capabilities.power || store.capabilities.climate { climateAndPowerSections(status) }
                        if store.capabilities.windows || store.capabilities.trunk { bodySection(status) }
                        if store.capabilities.sentryControl { sentrySection(status) }
                        if !hasControls { unavailableCard }
                        commandStatus
                        safetyNote
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                } else {
                    ProgressView().padding(.top, 120)
                }
            }
            .background(Color.mgBackground.ignoresSafeArea())
            .navigationTitle("控车")
        }
    }

    private var hasControls: Bool {
        store.capabilities.lock || store.capabilities.power || store.capabilities.climate ||
            store.capabilities.windows || store.capabilities.trunk || store.capabilities.sentryControl
    }

    private func lockSection(_ status: VehicleStatus) -> some View {
        let isLocked = status.isLocked
        return CardContainer {
            VStack(spacing: 16) {
                sectionHeader("车辆状态控制", icon: "key.fill")
                ControlRow(
                    icon: isLocked == false ? "lock.open.fill" : "lock.fill",
                    title: "车门",
                    subtitle: lockText(isLocked),
                    isOn: isLocked == false,
                    isBusy: store.busyTag == .lock
                ) {
                    showLockConfirm = true
                }
                .disabled(isLocked == nil || store.isSending)
                .alert(isLocked == true ? "确认解锁车门？" : "确认锁闭车门？", isPresented: $showLockConfirm) {
                    Button(isLocked == true ? "解锁" : "锁车", role: .destructive) {
                        Task { await store.toggleLock() }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text(isLocked == true ? "解锁后车辆将处于可进入状态，请确认周围环境安全。" : "锁车前请确认车内无人、车窗和后备箱状态安全。")
                }
            }
        }
    }

    @ViewBuilder
    private func climateAndPowerSections(_ status: VehicleStatus) -> some View {
        if store.capabilities.power {
            CardContainer {
                VStack {
                    sectionHeader("动力系统", icon: "power")
                    ControlRow(
                        icon: "power",
                        title: "远程启动",
                        subtitle: status.isPoweredOn.map { $0 ? "车辆已上电启动" : "车辆已熄火下电" } ?? "状态未知",
                        isOn: status.isPoweredOn == true,
                        isBusy: store.busyTag == .power
                    ) {
                        if status.isPoweredOn == true {
                            Task { await store.togglePower() }
                        } else {
                            showPowerConfirm = true
                        }
                    }
                    .disabled(status.isPoweredOn == nil || store.isSending)
                    .alert("确认远程启动车辆？", isPresented: $showPowerConfirm) {
                        Button("启动", role: .destructive) { Task { await store.togglePower() } }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("请确保车辆停放在安全位置，挡位处于 P 挡。")
                    }
                }
            }
        }
        if store.capabilities.climate { climateSection(status) }
    }

    private func climateSection(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    sectionHeader("空调", icon: "snowflake")
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { status.climateOn ?? false },
                            set: { _ in Task { await store.toggleClimate() } }
                        )
                    )
                    .labelsHidden()
                    .tint(.mgRed)
                    .disabled(status.climateOn == nil || store.isSending)
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("设定温度").font(.caption).foregroundStyle(Color.mgGray)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(status.targetTemperature.map { "\(Int(temperatureDraft ?? $0))" } ?? "—")
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.mgInk)
                            Text("°C").font(.headline).foregroundStyle(Color.mgGray)
                        }
                    }
                    Spacer()
                    Text(status.indoorTemperature.map { "车内 \(Int($0))°C" } ?? "车内温度未知")
                        .font(.caption)
                        .foregroundStyle(Color.mgGray)
                }

                Slider(
                    value: Binding(
                        get: { temperatureDraft ?? status.targetTemperature ?? 24 },
                        set: { temperatureDraft = $0 }
                    ),
                    in: 18...30,
                    step: 1,
                    onEditingChanged: { editing in
                        guard !editing, let value = temperatureDraft else { return }
                        Task {
                            await store.setTemperature(value)
                            temperatureDraft = nil
                        }
                    }
                )
                .tint(.mgRed)
                .disabled(status.climateOn != true || store.isSending)
                Text(status.climateOn == true ? "滑动调节目标温度，松开后下发一次指令" : "开启空调后可调节温度")
                    .font(.caption2)
                    .foregroundStyle(Color.mgGray)
            }
        }
    }

    private func bodySection(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(spacing: 16) {
                sectionHeader("车身", icon: "car.fill")
                if store.capabilities.windows {
                    ControlRow(
                        icon: "rectangle.split.3x1",
                        title: "车窗",
                        subtitle: status.windowSummary,
                        isOn: (status.openWindowCount ?? 0) > 0,
                        isBusy: store.busyTag == .windows
                    ) {
                        Task { await store.toggleWindows() }
                    }
                    .disabled(status.openWindowCount == nil || store.isSending)
                }
                if store.capabilities.windows && store.capabilities.trunk { Divider().overlay(Color.mgDivider) }
                if store.capabilities.trunk {
                    ControlRow(
                        icon: "shippingbox.fill",
                        title: "后备箱",
                        subtitle: status.trunkOpen.map { $0 ? "后备箱已打开" : "后备箱已关闭" } ?? "状态未知",
                        isOn: status.trunkOpen == true,
                        isBusy: store.busyTag == .trunk
                    ) {
                        Task { await store.toggleTrunk() }
                    }
                    .disabled(status.trunkOpen == nil || store.isSending)
                }
            }
        }
    }

    private func sentrySection(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack {
                sectionHeader("车辆守护", icon: "eye.fill")
                ControlRow(
                    icon: "eye.fill",
                    title: "哨兵模式",
                    subtitle: status.sentryModeStatus.map { "状态码 \($0)" } ?? "状态未知",
                    isOn: status.sentryModeStatus == 2,
                    isBusy: store.busyTag == .sentry
                ) {
                    Task { await store.toggleSentry() }
                }
                .disabled(store.isSending)
            }
        }
    }

    private var unavailableCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 8) {
                Label("在线控制尚未开放", systemImage: "shield.lefthalf.filled")
                    .font(.headline)
                    .foregroundStyle(Color.mgInk)
                Text("锁车和哨兵模式需完成本人车辆双向受控验证；其他控制因抓包未确认而保持禁用。")
                    .font(.footnote)
                    .foregroundStyle(Color.mgGray)
            }
        }
    }

    @ViewBuilder
    private var commandStatus: some View {
        switch store.commandPhase {
        case .idle:
            EmptyView()
        case .submitting:
            statusBanner("正在提交指令，请勿重复点击")
        case .waiting:
            statusBanner("指令已提交，正在等待车辆执行结果")
        case .resultUnknown:
            statusBanner("结果未知：请查看刷新后的车辆状态，不要重发指令")
        }
    }

    private func statusBanner(_ text: String) -> some View {
        Label(text, systemImage: "clock.badge.exclamationmark")
            .font(.footnote)
            .foregroundStyle(Color.mgInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgAmber.opacity(0.12)))
    }

    private var safetyNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle").font(.caption)
            Text("控制请求不会因超时或鉴权错误自动重发。请确保车辆处于安全停放状态再操作。")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.mgGray)
        .padding(.horizontal, 6)
    }

    private func lockText(_ locked: Bool?) -> String {
        guard let locked else { return "车锁状态未知" }
        return locked ? "车辆已上锁" : "车辆已解锁"
    }

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.mgRed)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.mgInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

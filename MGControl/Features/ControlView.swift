import SwiftUI

struct ControlView: View {
    @Environment(VehicleStore.self) private var store
    @State private var showUnlockConfirm = false
    @State private var showPowerConfirm = false
    @State private var temperatureDraft: Double?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let status = store.status {
                    VStack(spacing: 16) {
                        lockSection(status)
                        climateSection(status)
                        bodySection(status)
                        safetyNote
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                } else {
                    ProgressView()
                        .padding(.top, 120)
                }
            }
            .background(Color.mgBackground.ignoresSafeArea())
            .navigationTitle("控车")
        }
    }

    private func lockSection(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(spacing: 16) {
                sectionHeader("车辆状态控制", icon: "key.fill")

                ControlRow(
                    icon: status.isLocked ? "lock.fill" : "lock.open.fill",
                    title: "车门",
                    subtitle: status.isLocked ? "车辆已上锁" : "车辆已解锁",
                    isOn: !status.isLocked,
                    isBusy: store.busyTag == .lock
                ) {
                    if status.isLocked {
                        showUnlockConfirm = true
                    } else {
                        Task { await store.toggleLock() }
                    }
                }
                .alert("确认解锁车门？", isPresented: $showUnlockConfirm) {
                    Button("解锁", role: .destructive) {
                        Task { await store.toggleLock() }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("解锁后车辆将处于可进入状态，请确认周围环境安全。")
                }

                Divider()
                    .overlay(Color.mgDivider)

                ControlRow(
                    icon: "power",
                    title: "远程启动",
                    subtitle: status.isPoweredOn ? "车辆已上电启动" : "车辆已熄火下电",
                    isOn: status.isPoweredOn,
                    isBusy: store.busyTag == .power
                ) {
                    if status.isPoweredOn {
                        Task { await store.togglePower() }
                    } else {
                        showPowerConfirm = true
                    }
                }
                .alert("确认远程启动车辆？", isPresented: $showPowerConfirm) {
                    Button("启动", role: .destructive) {
                        Task { await store.togglePower() }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("请确保车辆停放在安全位置，挡位处于 P 挡。")
                }
            }
        }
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
                            get: { status.climateOn },
                            set: { newValue in
                                Task { await store.toggleClimate() }
                            }
                        )
                    )
                    .labelsHidden()
                    .tint(.mgRed)
                    .disabled(store.isSending)
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("设定温度")
                            .font(.caption)
                            .foregroundStyle(Color.mgGray)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(Int(temperatureDraft ?? status.targetTemperature))")
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.mgInk)
                            Text("°C")
                                .font(.headline)
                                .foregroundStyle(Color.mgGray)
                        }
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "thermometer.medium")
                        Text("车内 \(Int(status.indoorTemperature))°C")
                            .font(.caption)
                    }
                    .foregroundStyle(Color.mgGray)
                }

                Slider(
                    value: Binding(
                        get: { temperatureDraft ?? status.targetTemperature },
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
                .disabled(!status.climateOn || store.isSending)

                Text(status.climateOn ? "滑动调节目标温度，松开后立即下发指令" : "开启空调后可调节温度")
                    .font(.caption2)
                    .foregroundStyle(Color.mgGray)
            }
        }
    }

    private func bodySection(_ status: VehicleStatus) -> some View {
        CardContainer {
            VStack(spacing: 16) {
                sectionHeader("车身", icon: "car.fill")

                ControlRow(
                    icon: "rectangle.split.3x1",
                    title: "车窗",
                    subtitle: status.windowSummary,
                    isOn: status.openWindowCount > 0,
                    isBusy: store.busyTag == .windows
                ) {
                    Task { await store.toggleWindows() }
                }

                Divider()
                    .overlay(Color.mgDivider)

                ControlRow(
                    icon: "shippingbox.fill",
                    title: "后备箱",
                    subtitle: status.trunkOpen ? "后备箱已打开" : "后备箱已关闭",
                    isOn: status.trunkOpen,
                    isBusy: store.busyTag == .trunk
                ) {
                    Task { await store.toggleTrunk() }
                }
            }
        }
    }

    private var safetyNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.caption)
            Text("远程控车依赖车辆网络信号，指令执行通常有 1–3 秒延迟；请确保车辆处于安全停放状态再操作。")
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.mgGray)
        .padding(.horizontal, 6)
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
    }
}

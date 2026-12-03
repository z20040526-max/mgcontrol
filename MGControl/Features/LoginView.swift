import SwiftUI

struct LoginView: View {
    @Environment(VehicleStore.self) private var store
    @State private var phone = ""
    @State private var code = ""
    @State private var captchaID = ""
    @State private var captchaValidate = ""
    @State private var countdown = 0
    @State private var countdownTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case phone
        case code
        case captcha
    }

    private var canLogin: Bool {
        phone.count >= 11 && code.count >= 4
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.mgInk, Color.mgDeepRed],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.top, 72)
                        .padding(.bottom, 40)
                    if store.mode == .online {
                        onlineFormCard
                    } else {
                        demoCard
                    }
                    Text(store.mode == .online ? "凭据仅用于本人车辆服务认证，Token 和标识保存在本机钥匙串。" : "演示模式不连接真实车辆，所有车辆和告警数据均为虚构。")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .padding(.top, 18)
                        .padding(.horizontal, 20)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task { await store.restoreSession() }
        .onDisappear { countdownTask?.cancel() }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.mgRed, lineWidth: 3)
                    .frame(width: 74, height: 74)
                    .rotationEffect(.degrees(45))
                Text("MG")
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 120, height: 108)

            Text("MG 控车")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("远程掌控，随时出发")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.6))
        }
    }

    private var onlineFormCard: some View {
        VStack(spacing: 14) {
            inputRow(icon: "iphone", placeholder: "请输入手机号", text: $phone, field: .phone)
                .keyboardType(.numberPad)
                .textContentType(.telephoneNumber)

            HStack(spacing: 12) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Color.mgGray)
                TextField("短信验证码", text: $code)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .code)
                Button {
                    Task { await sendCode() }
                } label: {
                    if store.isRequestingCode {
                        ProgressView()
                    } else {
                        Text(countdown > 0 ? "\(countdown)s" : "获取验证码")
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(countdown > 0 ? Color.mgGray : Color.mgRed)
                .disabled(countdown > 0 || store.isRequestingCode || phone.count < 11 || captchaID.isEmpty || captchaValidate.isEmpty)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgBackground))

            inputRow(icon: "checkmark.shield", placeholder: "网易 Captcha ID", text: $captchaID, field: .captcha)
            inputRow(icon: "person.badge.key", placeholder: "Captcha 校验结果", text: $captchaValidate, field: .captcha)

            Text("发送短信需要官方安全验证参数。请完成本人验证后填写，应用不会绕过验证码。")
                .font(.caption2)
                .foregroundStyle(Color.mgGray)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                focusedField = nil
                Task { await store.login(phone: phone, code: code) }
            } label: {
                HStack(spacing: 8) {
                    if store.isLoading { ProgressView().tint(.white) }
                    Text("登录并连接车辆").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(canLogin ? Color.mgRed : Color.mgRed.opacity(0.35))
                )
            }
            .disabled(!canLogin || store.isLoading)
            .padding(.top, 4)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
        .shadow(color: Color.black.opacity(0.2), radius: 24, x: 0, y: 12)
    }

    private var demoCard: some View {
        VStack(spacing: 18) {
            Image(systemName: "car.side.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.mgRed)
            Text("独立演示模式")
                .font(.headline)
                .foregroundStyle(Color.mgInk)
            Text("当前构建未配置个人在线签名实现。你可以体验完整演示界面；真实在线服务不会返回模拟结果。")
                .font(.footnote)
                .foregroundStyle(Color.mgGray)
                .multilineTextAlignment(.center)
            Button {
                Task { await store.login(phone: "13800138000", code: "8888") }
            } label: {
                HStack {
                    if store.isLoading { ProgressView().tint(.white) }
                    Text("进入演示")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgRed))
            }
            .disabled(store.isLoading)
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
        .shadow(color: Color.black.opacity(0.2), radius: 24, x: 0, y: 12)
    }

    private func inputRow(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        field: Field
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Color.mgGray)
            TextField(placeholder, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($focusedField, equals: field)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgBackground))
    }

    private func sendCode() async {
        focusedField = nil
        let sent = await store.requestCode(
            phone: phone,
            captcha: CaptchaValidation(captchaID: captchaID, validate: captchaValidate)
        )
        guard sent else { return }
        countdown = 60
        countdownTask?.cancel()
        countdownTask = Task {
            while !Task.isCancelled && countdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                countdown -= 1
            }
        }
    }
}
